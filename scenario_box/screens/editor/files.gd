extends RefCounted
## Opening, saving and saving by itself. The maker's own scenarios are packs in a folder of ours, so that the
## Scenarios page can play them and a finished one can be copied into `mods` as it is.
##
## Every read goes through the pack reader, which trusts nothing, also in our own folder: a pack there may
## have come from somebody else.

const MINE := "user://scenario_box/mine"
const KEPT := "user://scenario_box/autosave"
const MOST_KEPT := 8 * 1024 * 1024
const SHARED := ["people", "unit_types"]      # what all scenarios of a pack have in common
const MEDIA := ["ogg", "mp3", "wav", "qoa", "png"]     # as in reader.gd
const MOST_COPIED := 128 * 1024 * 1024  # sounds and pictures that go along into a copy
const MOST_RAMPS := 12             # on one plateau, as map_check.gd has it

var load_part: Callable          # "format/reader.gd" -> script
var home := ""                    # the folder of the mod, for the faces that come with it
var words_list := {}
var writer: RefCounted
var media_reader: RefCounted:     # format/media.gd. Whoever saves a scenario without the editor doesn't have to bring it
	get:
		if media_reader == null:
			media_reader = load_part.call("format/media.gd").new()
		return media_reader
var mine := MINE
var kept := KEPT
var why := ""

## What is open: `folder`, `name`, and the date of the file when it was read or written last.
var folder := ""
var name := ""
var _date := 0
var _bytes := 0                    # its size then. Dates count whole seconds, and an assistant can write in the same one as we do
var _unread := false               # another program changed the file, and what it wrote can't be read
var _reader: RefCounted
var _title_before := ""            # as it stands in the file
## The safety copy of a scenario that has no file yet. Each has one of its own, so that none takes another's place.
var _new_kept := ""


func reader(of: String) -> RefCounted:
	var made = load_part.call("format/reader.gd").new()
	made.words_list = words_list
	return made if made.open(of) else null


## The scenarios of the maker: [{folder, name, title, about, date, scenario}], the one changed last comes first.
func own() -> Array:
	if not DirAccess.dir_exists_absolute(mine):
		return []
	var out := in_folders(Array(DirAccess.get_directories_at(mine)).map(func(n: String) -> String: return mine.path_join(n)))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.date > b.date)
	return by_campaign(out)


## The missions of a campaign stand together, where the first of them in the list would, and in the order in which they are played.
static func by_campaign(out: Array) -> Array:
	var together := []
	for one in out:
		if one.campaign == "":
			together.append(one)
		elif not one in together:
			var with: Array = out.filter(func(other: Dictionary) -> bool: return other.folder == one.folder and other.campaign != "")
			with.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [a.number, a.step] < [b.number, b.step])
			together.append_array(with)
	return together


## Takes a pack of the maker's own out of their list. It isn't deleted: the folder moves to `removed`, beside `mine`. Gives where it
## lies now, or "" with `why`.
func put_aside(of: String) -> String:
	why = ""
	# Only a folder that lies straight in `mine`, never `mine` itself.
	if of.get_base_dir() != mine or of.get_file() in ["", ".", ".."] or of == folder:
		why = "open" if of == folder else "folder"
		return ""
	var to := mine.get_base_dir().path_join("removed")
	DirAccess.make_dir_recursive_absolute(to)
	to = to.path_join("%s_%d" % [of.get_file(), Time.get_unix_time_from_system()])
	while DirAccess.dir_exists_absolute(to):
		to += "_2"
	if DirAccess.rename_absolute(of, to) != OK:
		why = "move"
		return ""
	return to


## Back into the list. False if something else has its name by now.
func take_back(from: String, of: String) -> bool:
	return of.begins_with(mine + "/") and not DirAccess.dir_exists_absolute(of) and DirAccess.rename_absolute(from, of) == OK


## Takes a scenario that was never saved out of the list. It moves to "removed" like a saved one. Gives its new file, or "".
func put_new_aside(file: String) -> String:
	if file.get_base_dir() != kept or not file.ends_with(".json") or file == kept_file():
		return ""
	var to := mine.get_base_dir().path_join("removed")
	DirAccess.make_dir_recursive_absolute(to)
	to = to.path_join("%s_%d" % [file.get_file().get_basename(), Time.get_unix_time_from_system()])
	while FileAccess.file_exists(to + ".json"):
		to += "_2"
	to += ".json"
	return to if DirAccess.rename_absolute(file, to) == OK else ""


func take_new_back(from: String, to: String) -> bool:
	return to.get_base_dir() == kept and not FileAccess.file_exists(to) and DirAccess.rename_absolute(from, to) == OK


func in_folders(folders: Array) -> Array:
	var out := []
	for one in folders:
		var from := reader(one)
		if from == null:
			continue
		var order := _in_campaign(from)
		# The same numbers as on the Scenarios page, where missions that stand in for one another share one.
		var chapters: Dictionary = load_part.call("format/campaign.gd").chapters(from) if order.name != "" and from.campaigns.values().all(func(c: Variant) -> bool: return c is Dictionary) else {}
		for n in from.scenarios:
			out.append({"folder": one, "name": n, "campaign": order.title if n in order.all else "", "step": order.all.find(n), "number": chapters.get(n, {}).get("number", order.all.find(n) + 1),
				"fork": chapters.get(n, {}).get("fork", false), "title": from.words(from.scenarios[n].get("title", n)),
				"about": from.words(from.scenarios[n].get("about", "")), "date": FileAccess.get_modified_time(_file(one, n)),
				"scenario": from.scenarios[n]})
	return out


# The first campaign of a pack: {name, title, all}, with its scenarios in order.
func _in_campaign(from: RefCounted) -> Dictionary:
	for called in from.campaigns:
		var c: Variant = from.campaigns[called]
		if not c is Dictionary or not c.get("missions") is Dictionary:
			continue
		var some := []
		for m in in_order(c):
			var about: Variant = c.missions[m]
			if about is Dictionary and about.get("scenario") is String and not about.scenario in some:
				some.append(about.scenario)
		if some.size() > 1:
			var title: String = from.words(c.get("title", "")).strip_edges() if c.get("title") is String else ""
			return {"name": called, "title": title if title != "" else from.folder.get_file(), "all": some}
	return {"name": "", "title": "", "all": []}


## The missions of a campaign as a player meets them who wins: from the first one along the ways that always hold, then what only
## a condition or a defeat leads to, and last those that nothing leads to.
static func in_order(campaign: Dictionary) -> Array:
	var missions: Dictionary = campaign.missions
	var out := []
	var todo: Array = [campaign.get("start")] + missions.keys()
	while not todo.is_empty() and out.size() < 200:
		var m: Variant = todo.pop_front()
		if m in out or not missions.has(m):
			continue
		out.append(m)
		var next: Variant = missions[m].get("next") if missions[m] is Dictionary else null
		var ways: Array = next.filter(func(way: Variant) -> bool: return way is Dictionary) if next is Array else []
		var always: Array = ways.filter(func(way: Dictionary) -> bool: return not way.has("if") and str(way.get("ended", "")) == "won")
		todo = (always + ways).map(func(way: Dictionary) -> Variant: return way.get("to")) + todo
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
	_new_kept = ""
	folder = of
	name = which
	_unread = false
	_note_date()
	_title_before = words(from.scenarios[which].get("title", "")).strip_edges()
	return from.scenarios[which]


## A pack of its own with one empty scenario. Nothing is written before the first save.
func fresh(title: String) -> Dictionary:
	_reader = null
	name = ""
	_become_new()
	return {
		"format": 1, "version": "0.1", "title": title, "map": {"code": ""},
		"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}},
		"seats": {"first": {"name": "Commander", "side": "west"}}, "places": {}, "groups": {}, "goals": {}, "events": {},
	}


## From now on this is a scenario of the maker's own, whatever it was opened from. A copy belongs to no campaign any more, so what
## that remembers becomes values of its own.
func make_copy(scenario: Dictionary) -> void:
	for campaign in _reader.campaigns.values():
		var known: Variant = campaign.get("remember")
		if name in _scenarios_in(campaign) and known is Dictionary and scenario.get("values", {}) is Dictionary:
			scenario["values"] = scenario.get("values", {}).merged(known.duplicate(true))
	_reader.campaigns = {}
	_reader.pack.erase("campaigns")
	_become_new()


## The same for a scenario that nobody opened here, from a pack that somebody else has read.
func copy_of(from: RefCounted) -> void:
	_reader = from
	name = ""
	_title_before = ""
	_become_new()


## Copies a pack with all of its missions, its campaign, words, people, dry runs, sounds and pictures into a new one of the maker's own.
## Only what the reader let through goes along. Gives the new folder, or "" with `why`.
func copy_pack(of: String, title: String) -> String:
	why = "start.copy_unread"
	var from: RefCounted = load_part.call("format/reader.gd").new()
	from.words_list = words_list
	from.with_pieces = true
	if not from.open(of):
		return ""
	# What can't be read now would be missing in the copy, and nobody would notice before a player does.
	for part in ["scenarios", "campaigns", "pieces"]:
		if from.pack.get(part, []) is Array and from.pack.get(part, []).size() != from.get(part).size():
			return ""
	var media: Array = from.files.keys().filter(func(path: String) -> bool: return path.get_extension() in MEDIA)
	if media.reduce(func(sum: int, path: String) -> int: return sum + from.files[path], 0) > MOST_COPIED:
		why = "start.copy_too_large"
		return ""
	var written := {}
	for n in from.texts:
		written["text/%s.json" % n] = from.texts[n]
	for part in ["scenarios", "campaigns", "pieces"]:
		for n in from.get(part):
			written["%s/%s.json" % [part, n]] = from.get(part)[n]
	for path in from.files:
		if path.get_base_dir() == "dry" and path.get_extension() == "json":
			var plan: Variant = from._read(path)
			if plan == null:
				return ""
			written[path] = plan
	var free := _free_name(title)
	var mod: Variant = from._read("mod.json") if from.files.has("mod.json") else null
	var needs: Array = mod.depends.filter(func(x: Variant) -> bool: return from.is_name(x)) if mod is Dictionary and mod.get("depends") is Array else []
	if not "scenario_box" in needs:
		needs.push_front("scenario_box")
	written["mod.json"] = {"id": free, "name": title, "version": "0.1", "depends": needs}
	# Its page on Nexus Mods, its name and what was new in each version belong to the one it was copied from.
	var pack: Dictionary = from.pack.duplicate(true)
	pack.erase("name")
	pack.erase("changes")
	if pack.get("pages") is Dictionary and mod is Dictionary:
		pack.pages.erase(mod.get("id"))
	written["pack.json"] = pack
	var called: String = _in_campaign(from).name
	if called != "":
		written["campaigns/%s.json" % called]["title"] = title
	why = "start.copy_failed"
	var to := mine.path_join(free)
	if DirAccess.make_dir_recursive_absolute(to.path_join("scenarios")) != OK:
		return ""
	if not written.keys().all(func(path: String) -> bool: return _write(to, path, written[path])) \
			or not media.all(func(path: String) -> bool: return _write_bytes(to, path, from.bytes(path))):
		_take_down(to)
		return ""
	why = ""
	return to


func _scenarios_in(campaign: Dictionary) -> Array:
	var missions: Variant = campaign.get("missions")
	return missions.values().map(func(m: Variant) -> String: return str(m.get("scenario", "")) if m is Dictionary else "") if missions is Dictionary else []


# --- The other missions of the pack --------------------------------------------------------------

## Writes a campaign of the open pack, and names it in pack.json.
func save_campaign(called: String, data: Dictionary) -> bool:
	if not is_mine() or not _is_plain(called):
		return false
	var file := "campaigns/%s.json" % called
	var good := _write(folder, file, data) and _name_in_pack("campaigns", called)
	look_again()
	if good and data.get("title") is String:
		_name_mod(words(data.title))
	return good


## Another scenario in the open pack. Gives its name, or "" if it couldn't be written.
func add_scenario(title: String, scenario: Dictionary) -> String:
	if not is_mine():
		return ""
	var plain := _plain_name(title)
	var out := plain
	var i := 2
	while FileAccess.file_exists(_file(folder, out)):
		out = "%s_%d" % [plain, i]
		i += 1
	if not _write(folder, "scenarios/%s.json" % out, scenario) or not _name_in_pack("scenarios", out):
		return ""
	look_again()
	return out


## From now on every mission of the pack knows this person.
func share_person(called: String, about: Dictionary) -> bool:
	var good := is_mine() and _change_file("pack.json", func(pack: Dictionary) -> void:
		var all: Dictionary = pack.people if pack.get("people") is Dictionary else {}
		all[called] = about.duplicate(true)
		pack["people"] = all)
	look_again()
	return good


# A person of the campaign is the same in all missions. So what was changed about them here counts for the others, too, and a
# scenario that has them with older words lets go of those.
func _share_changes(scenario: Dictionary) -> void:
	var from := reader(folder)
	var own: Variant = scenario.get("people")
	if from == null or from.campaigns.is_empty() or not own is Dictionary or not from.pack.get("people") is Dictionary:
		return
	var both: Array = own.keys().filter(func(p: Variant) -> bool: return own[p] is Dictionary and from.pack.people.has(p))
	if both.is_empty():
		return
	if both.any(func(p: Variant) -> bool: return JSON.stringify(own[p], "", true) != JSON.stringify(from.pack.people[p], "", true)):
		_change_file("pack.json", func(pack: Dictionary) -> void:
			for p in both:
				pack.people[p] = own[p].duplicate(true))
	for n in from.scenarios:
		var theirs: Variant = from.scenarios[n].get("people")
		if n != name and theirs is Dictionary and both.any(func(p: Variant) -> bool: return theirs.has(p)):
			_change_file("scenarios/%s.json" % n, func(other: Dictionary) -> void:
				for p in both:
					other.people.erase(p)
				if other.people.is_empty():
					other.erase("people"))
	look_again()


func _name_in_pack(part: String, called: String) -> bool:
	return _change_file("pack.json", func(pack: Dictionary) -> void:
		var all: Array = pack[part] if pack.get(part) is Array else []
		if not called in all:
			all.append(called)
		pack[part] = all)


# Others see the name of the mod: the campaign's, once there is one.
func _name_mod(title: String) -> void:
	if title.strip_edges() != "":
		_change_file("mod.json", func(mod: Dictionary) -> void: mod["name"] = title.strip_edges())


# Reads a file of the open pack, changes it and writes it. One that can't be read stays as it is.
func _change_file(path: String, how: Callable) -> bool:
	var file := folder.path_join(path)
	if not is_mine() or not _is_inside(folder, path) or not FileAccess.file_exists(file) or FileAccess.get_size(file) > 4 * 1024 * 1024:
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file)) != OK or not json.data is Dictionary:
		return false
	var before := JSON.stringify(json.data)
	how.call(json.data)
	return JSON.stringify(json.data) == before or _write(folder, path, json.data)


func _become_new(kept_as := "") -> void:
	folder = ""
	_date = 0
	_unread = false
	_new_kept = kept_as
	while _new_kept == "" or kept_as == "" and FileAccess.file_exists(_new_kept):
		_new_kept = kept.path_join("new_%d_%04d.json" % [Time.get_unix_time_from_system(), randi() % 10000])


func let_go() -> void:
	_become_new()


## What is open was let go of, and its pack lies here now: in the maker's list again, or taken out of it. Sounds and pictures are
## read from there.
func follow(of: String) -> void:
	var from := reader(of)
	if from == null or not from.scenarios.has(name):
		return
	_reader = from
	media_reader.forget()
	_not_media.clear()
	if of.begins_with(mine + "/"):
		folder = of
		_new_kept = ""
		_unread = false
		_note_date()


func is_mine() -> bool:
	return folder.begins_with(mine + "/")


## The words behind "@bridge.title", for the names that the window shows.
func words(text: Variant) -> String:
	return _reader.words(text) if _reader != null else str(text)


func save(scenario: Dictionary) -> bool:
	why = ""
	too_much = ""
	var safe := kept_file()
	var before := [folder, name, _title_before]
	var made := ""
	# Somebody may have thrown the pack away while it was open here. A scenario alone would never be found again.
	if folder == "" or not is_mine() or not FileAccess.file_exists(folder.path_join("pack.json")):
		if not _make_pack(scenario):
			return false
		made = folder
	if not _write(folder, "scenarios/%s.json" % name, scenario):
		why = "write"
		if made != "":
			# A pack without its scenario is found by nobody, and neither is a safety copy that belongs to it.
			folder = before[0]
			name = before[1]
			_title_before = before[2]
			_take_down(made)
		return false
	_unread = false
	_note_date()
	_name_pack(scenario)
	_share_changes(scenario)
	forget_kept(safe)
	if _reader == null or _reader.folder != folder:
		look_again()
	too_much = wrong_shape(scenario)
	var kb := FileAccess.get_size(_file(folder, name)) / 1024
	if too_much == "" and kb >= limit("file_kb"):
		too_much = "The file has %d KB, at most %d." % [kb, limit("file_kb")]
	if too_much == "":
		var again := reader(folder)
		if again == null or not again.scenarios.has(name):
			var file := "scenarios/%s.json" % name
			var wrong: Array = again.found.filter(func(f: Dictionary) -> bool: return f.file == file) if again != null else []
			too_much = wrong[0].text if not wrong.is_empty() else "The pack can't be read."
	return true

## After `save`: why what was saved can't be opened again as it is, or "".
var too_much := ""


func _make_pack(scenario: Dictionary) -> bool:
	var title := words(scenario.get("title", ""))
	var free := _free_name(title)
	var to := mine.path_join(free)
	if DirAccess.make_dir_recursive_absolute(to.path_join("scenarios")) != OK:
		why = "write"
		return false
	# What a stranger's pack.json says is never used as a file name: only the names that the reader let through.
	var pack := {"format": 1, "languages": ["en"], "scenarios": [free]}
	var texts := {}
	why = "write"
	if _reader != null:
		# A copy of somebody's scenario keeps its people, its words, and the sounds and pictures it uses.
		for part in SHARED:
			if _reader.pack.get(part) is Dictionary:
				pack[part] = _reader.pack[part].duplicate(true)
		texts = _reader.texts
		if not texts.is_empty():
			pack.languages = texts.keys()
	for language in pack.languages:
		if not _write(to, "text/%s.json" % language, texts.get(language, {})):
			_take_down(to)
			return false
	var mod := {"id": free, "name": title if title != "" else free, "version": "0.1", "depends": ["scenario_box"]}
	if not _write(to, "mod.json", mod) or not _write(to, "pack.json", pack):
		_take_down(to)
		return false
	if _reader != null and not _copy_media(scenario, pack.get("people"), to):
		_take_down(to)
		return false
	var clips := {}
	if _reader != null and _reader.pack.get("clips") is Dictionary:
		for file in _reader.pack.clips:
			if file.begins_with("media/") and _is_inside(to, file) and FileAccess.file_exists(to.path_join(file)) and not _reader.clip(file).is_empty():
				clips[file] = _reader.clip(file)
	if not clips.is_empty():
		pack["clips"] = clips
		if not _write(to, "pack.json", pack):
			_take_down(to)
			return false
	why = ""
	folder = to
	name = free
	_title_before = str(mod.name)
	return true


# Removes a pack that was begun a moment ago and couldn't be finished. It holds nothing but what we wrote.
func _take_down(to: String, deep := 0) -> void:
	if not to.begins_with(mine + "/") or to.simplify_path() != to or deep > 8:
		return
	var at := DirAccess.open(to)
	for n in at.get_directories() if at != null else PackedStringArray():
		if not at.is_link(n):
			_take_down(to.path_join(n), deep + 1)
	for n in DirAccess.get_files_at(to) if at != null else PackedStringArray():
		DirAccess.remove_absolute(to.path_join(n))
	DirAccess.remove_absolute(to)


func _copy_media(scenario: Dictionary, people_: Variant, to: String) -> bool:
	var named := {}
	_named_in(scenario, named, 0)
	_named_in(people_, named, 0)
	var room := MOST_COPIED
	for path in named:
		if _reader.has_file(path, path.get_extension()):
			var bytes: PackedByteArray = _reader.bytes(path)
			if bytes.is_empty():       # gone meanwhile. An empty file would look as if it were there
				continue
			room -= bytes.size()
			if room >= 0 and not _write_bytes(to, path, bytes):
				return false
	return true


static func _named_in(value: Variant, into: Dictionary, deep: int) -> void:
	if value is String and value.get_extension() in MEDIA:
		into[value] = true
	elif deep < 12 and (value is Dictionary or value is Array):
		for one in value.values() if value is Dictionary else value:
			_named_in(one, into, deep + 1)


# Others see the name of the mod. A pack with this one scenario is called like it, also after it got another title.
func _name_pack(scenario: Dictionary) -> void:
	var title := words(scenario.get("title", "")).strip_edges()
	if title == "" or title == _title_before:
		return
	var file := folder.path_join("mod.json")
	var pack := reader(folder)
	if pack == null or pack.scenarios.size() != 1 or not FileAccess.file_exists(file) or FileAccess.get_size(file) > 64 * 1024:
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file)) != OK or not json.data is Dictionary or json.data.get("name") == title:
		return
	# A name that the maker wrote there by hand stays.
	if not json.data.get("name") is String or json.data.name != _title_before:
		return
	json.data["name"] = title
	if _write(folder, "mod.json", json.data):
		_title_before = title


# Nothing is ever written outside the maker's own pack, whatever a name looks like.
func _write(to: String, path: String, data: Dictionary) -> bool:
	return _is_inside(to, path) and writer.save(to.path_join(path), data)


func _write_bytes(to: String, path: String, bytes: PackedByteArray) -> bool:
	if not _is_inside(to, path) or not path.get_extension() in MEDIA:
		return false
	var full := to.path_join(path)
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	# Whole or not at all, so that a full disk costs nobody the recording that was there.
	var f := FileAccess.open(full + ".part", FileAccess.WRITE)
	if f == null:
		return false
	var good := f.store_buffer(bytes)
	f.close()
	if good and DirAccess.rename_absolute(full + ".part", full) == OK:
		return true
	DirAccess.remove_absolute(full + ".part")
	return false


func _is_inside(to: String, path: String) -> bool:
	var full := to.path_join(path)
	return to.begins_with(mine + "/") and full.simplify_path() == full and full.begins_with(to + "/") and not path.contains("\\") and not path.contains(":")


## The dry runs of the open scenario that lie in its pack: {file: plan}. Those of a copy come along from where it was copied.
func dry_runs() -> Dictionary:
	var out := {}
	for path in _reader.files if _reader != null else []:
		if path.get_base_dir() == "dry" and path.get_extension() == "json" and out.size() < MOST_DRY_RUNS:
			var plan: Variant = _reader._read(path)
			if plan is Dictionary and plan.get("scenario") is String and plan.scenario == name:
				out[path.get_file().get_basename()] = plan
	return out

const MOST_DRY_RUNS := 40


## False if there is no file of the maker's own yet.
func save_dry_run(called: String, plan: Dictionary) -> bool:
	if folder == "" or not is_mine() or not _is_plain(called):
		return false
	plan["scenario"] = name
	return _write(folder, "dry/%s.json" % called, plan)


## Is there a dry run of this name in the pack, whichever mission it belongs to?
func has_dry_run(called: String) -> bool:
	return folder != "" and is_mine() and _is_plain(called) and FileAccess.file_exists(folder.path_join("dry/%s.json" % called))


static func _is_plain(called: String) -> bool:
	return RegEx.create_from_string("^[a-z0-9_]{1,60}\\z").search(called) != null


func drop_dry_run(called: String) -> void:
	var file := folder.path_join("dry/%s.json" % called)
	if folder != "" and is_mine() and _is_plain(called) and FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)


# "Hold the village!" becomes hold_the_village, or hold_the_village_2 when there is one.
func _free_name(title: String) -> String:
	var plain := _plain_name(title)
	var out := plain
	var i := 2
	while DirAccess.dir_exists_absolute(mine.path_join(out)):
		out = "%s_%d" % [plain, i]
		i += 1
	return out


static func _plain_name(title: String) -> String:
	var plain := ""
	for c in title.to_lower().left(40):
		plain += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else _in_plain(c)
	plain = plain.left(40)
	while plain.contains("__"):
		plain = plain.replace("__", "_")
	plain = plain.trim_prefix("_").trim_suffix("_")
	# Windows keeps names such as "con" and "nul" for itself.
	if plain == "" or not (plain[0] >= "a" and plain[0] <= "z") or plain in ["con", "prn", "aux", "nul"] or plain.length() == 4 and plain.left(3) in ["com", "lpt"]:
		plain = ("map_" + plain).trim_suffix("_")
	return plain


static func _file(of: String, which: String) -> String:
	return of.path_join("scenarios/%s.json" % which)


# --- Sounds and pictures ---------------------------------------------------------------------------

## The pack that is open, as it was read last, or null.
func pack_reader() -> RefCounted:
	return _reader


## The files of the pack may have changed: read them anew. What is open stays as it is.
func look_again() -> void:
	if folder == "":
		return
	media_reader.forget()
	var from := reader(folder)
	if from != null:
		_reader = from


## Every sound and picture of the pack: [{file, kind, sound, bytes, seconds, size}], by name.
func media() -> Array:
	var out := []
	if _reader == null:
		return out
	var all: Array = _reader.files.keys().filter(func(path: String) -> bool: return path.get_extension() in MEDIA)
	all.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for path in all:
		var kind: String = path.get_extension()
		out.append({"file": path, "kind": kind, "sound": _reader.is_sound(path), "bytes": FileAccess.get_size(_reader.folder.path_join(path)),
			"seconds": _reader.sound_seconds(path), "size": _reader.png_size(path) if kind == "png" else Vector2i.ZERO})
	return out


func has_sound(path: Variant) -> bool:
	return _reader != null and _reader.has_sound(path)


## Why a sound of the pack can't be played, in words, or "". Looking takes a while, so it is done again only for a file that changed.
func why_not_media(path: String) -> String:
	if not _reader.is_sound(path):
		return ""
	var file: String = _reader.folder.path_join(path)
	var now := "%s %d %d" % [file, FileAccess.get_size(file), FileAccess.get_modified_time(file)]
	if not _not_media.has(path) or _not_media[path][0] != now:
		_not_media[path] = [now, media_reader.why_no_sound(_reader.bytes(path), path.get_extension())]
	return _not_media[path][1]

var _not_media := {}


func most_to_send(kind: String) -> int:
	return load_part.call("send/parcel.gd").MOST_OF[kind]


## The rest of the open pack, without the open scenario itself.
func rest_of_pack() -> Dictionary:
	if _reader == null:
		return {}
	var others: Dictionary = _reader.scenarios.duplicate()
	others.erase(name)
	return {"scenarios": others, "people": _reader.pack.get("people")}


# Letters that names of files are full of, in the letters a file of a pack may have. What isn't here becomes "_".
const IN_PLAIN := {
	"a": "àáâãåāăąа", "ae": "äæ", "b": "б", "c": "çćčĉċ", "d": "ďđðд", "e": "èéêëēĕėęěеёэє", "f": "ф", "g": "ĝğġģгґ",
	"h": "ĥħ", "i": "ìíîïĩīĭįıиіїй", "j": "ĵ", "k": "ķк", "l": "ĺļľłл", "m": "м", "n": "ñńņňн", "o": "òóôõōŏőо", "oe": "öøœ",
	"p": "п", "r": "ŕŗřр", "s": "śŝşšșс", "ss": "ß", "t": "ţťțт", "th": "þ", "u": "ùúûũūŭůűųу", "ue": "ü", "v": "в", "w": "ŵ",
	"y": "ýÿŷы", "z": "źżžз", "zh": "ж", "kh": "х", "ts": "ц", "ch": "ч", "sh": "ш", "shch": "щ", "yu": "ю", "ya": "я", "": "ъь\u0301\u0306\u0308",
}


static func _in_plain(c: String) -> String:
	for to: String in IN_PLAIN:
		if IN_PLAIN[to].contains(c):
			return to
	return "_"


## What a file from the maker's PC will be called in the pack. `kind` is what it is by now: a .wav becomes a .qoa.
static func media_name(path: String, kind := "") -> String:
	var plain := ""
	for c in path.get_file().get_basename().to_lower().left(48):
		plain += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else _in_plain(c)
	plain = plain.left(48)
	while plain.contains("__"):
		plain = plain.replace("__", "_")
	plain = plain.trim_prefix("_").trim_suffix("_")
	if plain == "" or plain in ["con", "prn", "aux", "nul"] or plain.length() == 4 and plain.left(3) in ["com", "lpt"]:
		plain = ("file_" + plain).trim_suffix("_")
	if kind == "":
		var ending := path.get_extension().to_lower()
		kind = ending if ending in ["ogg", "mp3"] else "png" if ending in ["png", "jpg", "jpeg"] else "qoa"
	return "media/%s.%s" % [plain, kind]


## What `from_file` in edit/take_in.gd needs.
func taker(with_m4a := false) -> RefCounted:
	var made: RefCounted = load_part.call("edit/take_in.gd").new()
	made.media = load_part.call("format/media.gd")
	made.clips = load_part.call("edit/clips.gd")
	made.unzip = load_part.call("share/unzip.gd")
	made.most_sound = reader_script().MOST_SOUND
	if with_m4a:
		made.m4a = load_part.call("edit/m4a.gd")
		made.m4a_tables = load_part.call("edit/m4a_tables.gd")
	return made


## Is there a file with the name of this one and something else in it? `x` comes from `from_file`, or is made like that.
func is_other_media(x: Dictionary) -> bool:
	var there := folder.path_join(media_name(x.path, x.kind))
	return x.why == "" and FileAccess.file_exists(there) and FileAccess.get_file_as_bytes(there) != x.data


## Writes a sound or picture that came in into the pack. Gives its name there, or "" with `why`. What pack.json said about an older
## file with this name goes, because it belonged to that one.
func put_media(x: Dictionary, replace := false) -> String:
	why = x.why
	if why == "" and not is_mine():
		why = "write"
	if why != "":
		return ""
	var usual := media_name(x.path, x.kind)
	var to := usual
	var i := 2
	while not replace and FileAccess.file_exists(folder.path_join(to)) and FileAccess.get_file_as_bytes(folder.path_join(to)) != x.data:
		to = "%s_%d.%s" % [usual.get_basename(), i, usual.get_extension()]
		i += 1
	if FileAccess.file_exists(folder.path_join(to)) and FileAccess.get_file_as_bytes(folder.path_join(to)) == x.data:
		return to
	if not _write_bytes(folder, to, x.data):
		why = "media.not_written"
		return ""
	if not clip(to).is_empty():
		set_clips({to: null})
	return to


## Writes a sound that another part of the editor has made, such as a piece cut out of a longer one. As with `put_media`.
func add_clip(called: String, bytes: PackedByteArray, replace := false) -> String:
	var x: Dictionary = media_reader.look_through(bytes)
	if x.why == "" and x.kind == "wav":
		x.kind = "qoa"
		x.data = media_reader.qoa_from(x.data)
	if x.why == "" and x.data.size() > reader_script().MOST_SOUND:
		x.why = "media.too_large"
	return put_media({"path": called, "why": x.why, "kind": x.kind, "data": x.data}, replace)


## How a sound of the pack is trimmed and evened out: {"gain", "from", "to"}, each only if it is there.
func clip(file: String) -> Dictionary:
	return _reader.clip(file) if _reader != null else {}


## Changes that for some sounds, at once and in pack.json: {file: {"gain": 3.0, "from": null}}. What isn't named stays, null takes a
## value away, and null in place of an entry takes all of it away.
func set_clips(changes: Dictionary) -> bool:
	var now := {}
	var good := _change_file("pack.json", func(pack: Dictionary) -> void:
		var all: Dictionary = pack.clips if pack.get("clips") is Dictionary else {}
		for file in changes:
			var one: Dictionary = all[file] if all.get(file) is Dictionary and changes[file] != null else {}
			for key in changes[file] if changes[file] != null else {}:
				if changes[file][key] == null:
					one.erase(key)
				else:
					one[key] = snappedf(changes[file][key], 0.01)
			if one.is_empty():
				all.erase(file)
			else:
				all[file] = one
		if all.is_empty():
			pack.erase("clips")
		else:
			pack["clips"] = all
		now.merge(all))
	if good and _reader != null:
		_reader.pack["clips"] = now
		for file in changes:
			_reader.forget_clip(file)
			media_reader.forget_one(_reader, file)
	return good


# --- The faces that come with the Box ------------------------------------------------------------

const OUR_FACES := "art/faces.json"
const MOST_FACES := 200

var _faces := []
var _faces_read := false
var _face_pictures := {}


## [{file, name, of}]: where each lies in the mod, its name in the texts, and under which heading it stands. Empty without the list.
func faces() -> Array:
	if not _faces_read:
		_faces_read = true
		var json := JSON.new()
		var there := FileAccess.get_file_as_string(home.path_join(OUR_FACES)) if FileAccess.file_exists(home.path_join(OUR_FACES)) else ""
		if there != "" and json.parse(there) == OK and json.data is Dictionary and json.data.get("faces") is Array:
			_faces = json.data.faces.filter(func(f: Variant) -> bool:
				return f is Dictionary and f.get("name") is String and f.get("of") is String and f.get("file") is String and FileAccess.file_exists(home.path_join(f.file))).slice(0, MOST_FACES)
	return _faces


func face_picture(file: String) -> Texture2D:
	if not _face_pictures.has(file):
		var image: Image = media_reader.image_from(FileAccess.get_file_as_bytes(home.path_join(file)))
		if image != null:
			image.generate_mipmaps()
		_face_pictures[file] = ImageTexture.create_from_image(image) if image != null else null
	return _face_pictures[file]


## Copies one of them into the open pack, byte for byte. Gives its name there, or "" with `why`.
func add_face(file: String) -> String:
	why = "media.not_written"
	if not is_mine() or not faces().any(func(f: Dictionary) -> bool: return f.file == file):
		return ""
	var bytes := FileAccess.get_file_as_bytes(home.path_join(file))
	var usual := media_name(file)
	var to := usual
	var i := 2
	while FileAccess.file_exists(folder.path_join(to)) and FileAccess.get_file_as_bytes(folder.path_join(to)) != bytes:
		to = "%s_%d.png" % [usual.get_basename(), i]
		i += 1
	if bytes.is_empty() or not _write_bytes(folder, to, bytes):
		return ""
	why = ""
	return to


func reader_script() -> GDScript:
	return load_part.call("format/reader.gd")


func remove_media(path: String) -> bool:
	if not is_mine() or not _is_inside(folder, path) or not path.get_extension() in MEDIA:
		return false
	var good := DirAccess.remove_absolute(folder.path_join(path)) == OK
	if good and not clip(path).is_empty():
		set_clips({path: null})
	look_again()
	return good


# --- Somebody else changed the file --------------------------------------------------------------

## Was the file written by another program, such as an assistant or a text editor?
func is_changed_outside() -> bool:
	if folder == "":
		return false
	var now := FileAccess.get_modified_time(_file(folder, name))
	return now != 0 and (now != _date or FileAccess.get_size(_file(folder, name)) != _bytes or _unread)


func _note_date() -> void:
	_date = FileAccess.get_modified_time(_file(folder, name))
	_bytes = FileAccess.get_size(_file(folder, name))


## The same, but true only once for each time.
func changed_outside() -> bool:
	var now := FileAccess.get_modified_time(_file(folder, name)) if folder != "" else 0
	if now == 0 or now == _date and FileAccess.get_size(_file(folder, name)) == _bytes:
		return false
	_note_date()
	return true


func read_again() -> Dictionary:
	_unread = true
	var from := reader(folder)
	if from == null or not from.scenarios.has(name):
		why = from.found[0].text if from != null and not from.found.is_empty() else "unreadable"
		return {}
	why = wrong_shape(from.scenarios[name])
	if why != "":
		return {}
	_unread = false
	_reader = from
	return from.scenarios[name]


## The frame has to be right before anything can be shown: which part isn't, in words. What is wrong inside
## a single thing stays, because the problem list names it and it can be mended in the window.
func wrong_shape(scenario: Dictionary) -> String:
	var text := "\"%s\" has to hold named entries, written in { }."
	for key in ["map", "sides", "places", "groups"]:
		if not scenario.get(key, {}) is Dictionary:
			return text % key
	var map: Dictionary = scenario.get("map", {})
	if not map.get("code", "") is String:
		return "\"map.code\" has to be a text."
	for key in ["works", "buildings", "changes", "props", "craters"]:
		if not map.get(key, {}) is Dictionary:
			return text % ("map." + key)
	if map.get("country") != null:
		if not map.country is Dictionary:
			return text % "map.country"
		for key in map.country:
			if not map.country[key] is Dictionary:
				return text % ("map.country." + str(key))
	return _too_much(scenario)


# A window with tens of thousands of roads would stand still, so such a file isn't opened. The maker may have
# gone a little over what a battle allows, and has to be able to open that again and mend it. Hence twice as much.
func _too_much(scenario: Dictionary) -> String:
	var map: Dictionary = scenario.get("map", {})
	var layers := {"places": scenario.get("places", {}), "groups": scenario.get("groups", {})}
	for key in ["works", "buildings", "changes", "props", "craters"]:
		layers[key] = map.get(key, {})
	for key in map.country if map.get("country") is Dictionary else {}:
		layers[key] = map.country[key]
	var all := 0
	for layer in layers:
		var called := str(layer).left(40)
		var most := limit(layer)
		if layers[layer].size() > most * 2:
			return "There are %d entries in \"%s\", at most %d." % [layers[layer].size(), called, most]
		for n in layers[layer]:
			var entry: Variant = layers[layer][n]
			if not entry is Dictionary:
				continue
			for key in entry:
				if not entry[key] is Array:
					continue
				var fits := MOST_RAMPS if key == "ramps" else limit("path_points" if layer in ["places", "groups"] else "line_points")
				if entry[key].size() > fits * 2:
					return "\"%s\" in \"%s\" has %d entries in \"%s\", at most %d." % [str(n).left(40), called, entry[key].size(), str(key).left(40), fits]
				all += entry[key].size()
	if all > limit("map_points") * 2:
		return "All lines and outlines together have %d points, at most %d." % [all, limit("map_points")]
	return ""


## The people that the whole pack shares.
func people() -> Dictionary:
	var shared = _reader.pack.get("people") if _reader != null else null
	return shared.duplicate(true) if shared is Dictionary else {}


func check_name() -> String:
	return name if name != "" else "mission"


## The open scenario in a pack of its own that lies nowhere, for the checker and for dry runs.
func as_pack(scenario: Dictionary) -> RefCounted:
	var made = load_part.call("format/reader.gd").new()
	made.words_list = words_list
	made.pack = {"format": 1, "languages": ["en"], "scenarios": [check_name()]}
	made.scenarios = {check_name(): scenario}
	if _reader != null:
		for part in ["folder", "language", "files", "texts", "campaigns"]:
			made.set(part, _reader.get(part))
		made.pack = _reader.pack.duplicate()
	return made


## What the checker for whole packs says about the open scenario: {"reader", "checker", "found"}. The window and an assistant share it.
func check_all(scenario: Dictionary) -> Dictionary:
	var reader := as_pack(scenario)
	var checker: RefCounted = load_part.call("format/checker.gd").new()
	checker.setup(reader, load_part)
	checker.check()
	var file := "scenarios/%s.json" % check_name()
	return {"reader": reader, "checker": checker, "found": reader.found.filter(func(f: Dictionary) -> bool: return f.file == file)}


## The open scenario, ready to be played as it is, without a file: {"reader", "wrong"}, where `wrong` holds what stops it.
## Written and read once, so that a battle gets the same as from a file.
func to_play(scenario: Dictionary) -> Dictionary:
	var as_read: Variant = JSON.parse_string(writer.to_text(scenario))
	var made := check_all(as_read if as_read is Dictionary else {})
	return {"reader": made.reader, "wrong": _what_stops(made.checker, check_name())}


## The same on a processor core of its own, because with a large mission it takes long enough to be felt: {"thread", "reader", "checker"}.
## The two belong to that core until the thread is through, so everything they get is a copy. `ready_to_play` says what came of it.
func to_play_beside(scenario: Dictionary) -> Dictionary:
	var reader := as_pack({})
	for part in ["files", "texts", "campaigns"]:
		reader.set(part, reader.get(part).duplicate(true))
	# Everything that loads a script happens here.
	var checker: RefCounted = load_part.call("format/checker.gd").new()
	checker.setup(reader, load_part)
	var beside := {"thread": Thread.new(), "reader": reader, "checker": checker, "name": check_name()}
	var work: Callable = _check_beside.bind(load_part.call("format/writer.gd").new(), scenario.duplicate(true), reader, checker, check_name())
	if beside.thread.start(work, Thread.PRIORITY_LOW) != OK:
		beside.thread = null
		work.call()
	return beside


static func _check_beside(with: RefCounted, scenario: Dictionary, reader: RefCounted, checker: RefCounted, called: String) -> void:
	var as_read: Variant = JSON.parse_string(with.to_text(scenario))
	reader.scenarios = {called: as_read if as_read is Dictionary else {}}
	checker.check()


## Null while it isn't through, and then {"reader", "wrong"} as from `to_play`.
func ready_to_play(beside: Dictionary) -> Variant:
	if beside.thread != null:
		if beside.thread.is_alive():
			return null
		beside.thread.wait_to_finish()
		beside.thread = null
	return {"reader": beside.reader, "wrong": _what_stops(beside.checker, beside.name)}


# A campaign of the pack names scenarios that aren't open here.
func _what_stops(checker: RefCounted, called: String) -> Array:
	return checker.stops(called).filter(func(f: Dictionary) -> bool: return not f.file.begins_with("campaigns/"))


## How many of these a scenario may have.
func limit(what: String) -> int:
	if what == "starts":
		return int(words_list.get("map", {}).get("starts", [2, 6])[1])
	return int(words_list.get("limits", {}).get(what, 100))


# --- Saving by itself ----------------------------------------------------------------------------

## Where the safety copy of a scenario lies. Without a name: of the one that is open.
func kept_file(of := folder, which := name) -> String:
	if of != "":
		return kept.path_join(("%s/%s" % [of, which]).md5_text() + ".json")
	if _new_kept == "":
		_become_new()
	return _new_kept


## Beside the maker's file, never into it: only Save changes that one. `scripts` are the texts of triggers that still have a
## mistake, so that the scenario doesn't hold them, and `dry` the dry runs that lie in no file yet.
func keep(scenario: Dictionary, scripts := {}, dry := {}) -> bool:
	DirAccess.make_dir_recursive_absolute(kept)
	var data := {"of": folder, "name": name, "scenario": scenario}
	if not scripts.is_empty():
		data["scripts"] = scripts
	if not dry.is_empty() or folder == "":
		data["dry"] = dry
	if _reader != null:
		# A copy of somebody's scenario has no pack to find its people and words in yet, and a pack can be gone later.
		if folder == "":
			data["texts"] = _reader.texts
			data["media_of"] = _reader.folder
		for part in SHARED:
			if _reader.pack.get(part) is Dictionary:
				data[part] = _reader.pack[part]
	return writer.save(kept_file(), data)


func drop_kept() -> void:
	forget_kept(kept_file())


func forget_kept(file: String) -> void:
	if file.begins_with(kept + "/") and FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)


## What was kept for a scenario of the maker's own and never saved, or an empty Dictionary.
func kept_scenario(of := folder, which := name) -> Dictionary:
	return _read_kept(kept_file(of, which)).get("scenario", {})


## The unfinished scripts in a safety copy.
func kept_scripts(file: String) -> Dictionary:
	var all: Variant = _read_kept(file).get("scripts")
	return all if all is Dictionary else {}


## The dry runs in it: {name: plan}, or null if it says nothing about them.
func kept_dry_runs(file: String) -> Variant:
	var all: Variant = _read_kept(file).get("dry")
	if not all is Dictionary:
		return null
	var out := {}
	for n in all:
		if _is_plain(n) and all[n] is Dictionary and out.size() < MOST_DRY_RUNS:
			out[n] = all[n]
	return out


## Was the scenario's file written after its safety copy?
func is_kept_older(of: String, which: String) -> bool:
	return FileAccess.get_modified_time(_file(of, which)) > FileAccess.get_modified_time(kept_file(of, which))


## Scenarios that were never saved, and changes whose own file is gone or can't be read: [{file, title, date}], the last one first.
func kept_new() -> Array:
	var out := []
	for n in DirAccess.get_files_at(kept) if DirAccess.dir_exists_absolute(kept) else PackedStringArray():
		if not n.ends_with(".json"):
			continue
		var file := kept.path_join(n)
		var data := _read_kept(file)
		if not data.is_empty() and (n == "new.json" or n.begins_with("new_") or _is_homeless(data)):
			var title: String = _reader_of(data).words(data.scenario.get("title", ""))
			out.append({"file": file, "title": str(data.get("name", "")) if title.begins_with("@") else title, "date": FileAccess.get_modified_time(file)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.date > b.date)
	return out


# Nobody can open the scenario that this copy belongs to, so nobody would be asked about the copy either.
func _is_homeless(data: Dictionary) -> bool:
	var of: Variant = data.get("of")
	if not of is String or not of.begins_with(mine + "/") or of.simplify_path() != of or of.contains("\\"):
		return false
	var from := reader(of) if DirAccess.dir_exists_absolute(of) else null
	return from == null or not from.scenarios.has(data.get("name"))


## Goes on with one of those.
func take_kept(file: String) -> Dictionary:
	var data := _read_kept(file)
	if data.is_empty():
		return {}
	_reader = _reader_of(data)
	name = data.name if _reader.is_name(data.get("name")) else ""
	_become_new(file)
	return data.scenario


# The people and words that were kept with it, as if they had been read from a pack.
func _reader_of(data: Dictionary) -> RefCounted:
	var made = load_part.call("format/reader.gd").new()
	made.words_list = words_list
	made.pack = {"format": 1}
	for part in SHARED:
		if data.get(part) is Dictionary:
			made.pack[part] = data[part]
	for language in data.texts if data.get("texts") is Dictionary else {}:
		if made.is_name(language) and data.texts[language] is Dictionary:
			made.texts[language] = data.texts[language]
	if not made.texts.is_empty():
		made.language = made.texts.keys()[0]
	# Its sounds and pictures still lie where it was copied from, if that is still there.
	var from := reader(data.media_of) if data.get("media_of") is String and data.media_of != "" and DirAccess.dir_exists_absolute(data.media_of) else null
	if from != null:
		made.folder = from.folder
		made.files = from.files
		if from.pack.get("clips") is Dictionary:
			made.pack["clips"] = from.pack.clips
	return made


func _read_kept(file: String) -> Dictionary:
	if not FileAccess.file_exists(file) or FileAccess.get_size(file) > MOST_KEPT:
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(file))
	return data if data is Dictionary and data.get("scenario") is Dictionary and wrong_shape(data.scenario) == "" else {}
