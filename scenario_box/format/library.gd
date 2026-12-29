extends RefCounted
## Finds the scenarios there are, says what the Scenarios page shows about each, and keeps the player's progress.

const MOST_MOD := 65536             # bytes of a mod.json
const NOT_CHECKED := "It hasn't been checked yet, so nothing of it is used."
const LEVELS := ["easy", "normal", "hard"]
const PROGRESS := "user://scenario_box/progress.json"
const MOST_KEPT := 4 * 1024 * 1024      # bytes of the .json files of all packs that are kept open after their check. In memory they take many times that

var load_part: Callable          # "format/reader.gd" -> script
var words_list := {}
var language := "en"                 # or such as "pt_br"
var translations: RefCounted         # language.gd, or null
var progress_file := PROGRESS

var saves: RefCounted            # saves.gd, for the battles saved in the middle
var campaign_file := "user://scenario_box/campaigns.json"
var patience := 200               # milliseconds that `entries` waits for checks, so that usual packs are there at once

var _progress := {}
var _progress_is := "none"        # how the file was when it was read, see `own` in writer.gd
var _campaign: RefCounted
# folder -> what is known about the pack in it: {print, fresh, told, size, absent, is, first, used, job, entries}.
# "is": "waits", "now", "stopped" by the player, or "done". Only then anything of the pack may be used.
var _known := {}
var _ending := []                 # checks that were given up, and packs that were closed: they end by themselves
var _rests := true                # nobody looks at the list
var _installed := []              # what `entries` was told last


## `folders`: where packs may be, with the name of the mod: [{"folder", "name"}]. For a pack that came from
## another player also "absent", its voices and pictures, which may be missing, "title", and "received" for the page. For one that the
## player added in the game "added" ({"before"}, see share/shelf.gd). `installed`: ids of the mods that run.
## A pack that isn't checked yet has one entry with "checking" ("now", "waits" or "stopped") and a problem, so that nothing of it can be
## played. `tick` says when there is news, and then this is asked again.
## `wait`: whether it may take up to `patience`, for a list that is shown for the first time.
func entries(folders: Array, installed: Array, wait := true) -> Array:
	_installed = installed
	_read_progress()
	_rests = false
	var there := folders.filter(func(place): return FileAccess.file_exists(place.folder.path_join("pack.json")))
	var folders_now := there.map(func(place): return place.folder)
	for folder in _known.keys():
		if not folder in folders_now and not _known[folder].first:
			_give_up(_known[folder])
			_known.erase(folder)
	for place in there:
		_look_at(place)
	var until := Time.get_ticks_msec() + patience
	while wait and is_busy() and Time.get_ticks_msec() < until:
		if not tick():
			OS.delay_msec(1)
	var packs := there.map(func(place): return _pack(place, installed))
	# What the player made or added comes first, in the order in which it's there, and our demos last. Of those a campaign stands first,
	# because it's the place to begin, and what needs several players last.
	var ours := range(there.size()).filter(func(i): return there[i].get("ours", false))
	var sorted := ours.duplicate()
	sorted.sort_custom(func(a, b): return [_rank(packs[a]), a] < [_rank(packs[b]), b])
	var out := []
	for i in range(packs.size()).filter(func(n): return not n in ours) + sorted:
		out.append_array(packs[i])
	_close_some()
	return out


static func _rank(pack: Array) -> int:
	if pack.any(func(e): return e.has("chapter")):
		return 0
	return 2 if not pack.is_empty() and pack.all(func(e): return e.get("seats", 1) > 1) else 1


## Goes on with the checks, one after the other and small packs first. To be called in every frame. True if one is done.
func tick() -> bool:
	_ending = _ending.filter(func(job): return not job.is_done())
	var news := false
	var busy := false
	var next = null
	for folder in _known:
		var k: Dictionary = _known[folder]
		if k.is == "now" and k.job.is_done():
			k.is = "done"
			_speak(k.job.reader)
			news = true
		busy = busy or k.is == "now"
		if k.is == "waits" and (not _rests or k.first) and (next == null or [not k.first, k.size] < [not _known[next].first, _known[next].size]):
			next = folder
	# What the player waits for doesn't stand behind a stranger's huge pack.
	if next != null and (not busy or _known[next].first and not _known.values().any(func(k): return k.is == "now" and k.first)):
		_known[next].is = "now"
		_known[next].job = load_part.call("format/check_job.gd").new()
		_known[next].job.begin(next, _known[next].absent, words_list, load_part)
	return news


## Checks these packs before anybody asks for the list, unless `rest` is said. `tick` goes on with it.
func prepare(folders: Array) -> void:
	_rests = false
	for place in folders:
		if FileAccess.file_exists(place.folder.path_join("pack.json")):
			_look_at(place)


## The finished check of a pack (check_job.gd), if its files are still the same, or null. `place` as in `entries`.
func checked(place: Dictionary) -> RefCounted:
	if not _known.has(place.folder):
		return null
	var k: Dictionary = _look_at(place)
	k.used = Time.get_ticks_msec()
	if k.is == "done" and k.job != null:
		k.first = false          # whoever waited for it has it now
		return k.job
	return null


## Checks this pack before all others. The answer comes from `checked`.
func want(place: Dictionary) -> void:
	var k: Dictionary = _look_at(place)
	k.first = true
	if k.is == "stopped" or k.is == "done" and k.job == null:
		k.is = "waits"
	tick()


## The player doesn't want to wait for this pack. It stays unchecked until `want`, or until its files change.
func skip(folder: String) -> void:
	if _known.has(folder) and _known[folder].is in ["now", "waits"]:
		_give_up(_known[folder])
		_known[folder].is = "stopped"
		_known[folder].first = false


## Nobody looks at the list any more, so the checks don't take anything away from a battle. `entries` goes on with them.
## A pack that somebody asked for with `want` is still checked, unless `all`.
func rest(all := false) -> void:
	if all:
		for k in _known.values():
			_rests = _rests and not k.first
			k.first = false
	if _rests:
		return
	_rests = true
	for k in _known.values():
		if k.is == "now" and not k.first:
			_give_up(k)
			k.is = "waits"


## Whether a check is going on or waits for its turn.
func is_busy() -> bool:
	return _known.values().any(func(k): return k.is == "now" or k.is == "waits")


func _give_up(k: Dictionary) -> void:
	if k.job != null:
		k.job.stop()
		_ending.append(k.job)
		k.job = null


# What is known about a pack. All of it is forgotten once a file in it has changed.
func _look_at(place: Dictionary) -> Dictionary:
	var absent: Array = place.get("absent", [])
	var size := [0]
	var files := []
	_files_in(place.folder, 0, files, size)
	var print_ := hash([files, absent])
	var k: Dictionary = _known.get(place.folder, {})
	if k.is_empty() or k.print != print_ or not _is_same_inside(k):
		if not k.is_empty():
			_give_up(k)
		k = {"print": print_, "told": 0, "fresh": _just_written(files), "size": size[0], "absent": absent, "is": "waits", "first": k.get("first", false), "used": 0, "job": null, "entries": null}
		_known[place.folder] = k
	# In which language its entries are and which mods they lack. A pack that was closed has to be read again for that.
	var told := hash([language, _installed, _translated(place.folder)])
	if k.told != told:
		k.told = told
		k.erase("says")
		if k.is == "done" and k.job != null:
			if k.job.good:
				_speak(k.job.reader)
		elif k.is == "done":
			k.is = "waits"
	return k


# The time of a file counts whole seconds. One that was written just now may be written once more without a trace, so for those
# what is in them counts as well, until they are older than that: {files, sum, until}, or {}.
func _just_written(files: Array) -> Dictionary:
	var now := int(Time.get_unix_time_from_system())
	var fresh := files.filter(func(f): return f.size() == 3 and absi(f[2] - now) <= 2 and f[0].get_extension() == "json").map(func(f): return f[0])
	return {"files": fresh, "sum": _sum_of(fresh), "until": now + 4} if not fresh.is_empty() else {}


func _is_same_inside(k: Dictionary) -> bool:
	if k.fresh.is_empty():
		return true
	if _sum_of(k.fresh.files) != k.fresh.sum:
		return false
	if Time.get_unix_time_from_system() > k.fresh.until:
		k.fresh = {}
	return true


static func _sum_of(files: Array) -> int:
	return hash(files.map(func(path): return FileAccess.get_md5(path)))


# When the player's own translations of a pack were written.
func _translated(folder: String) -> Array:
	if translations == null:
		return []
	return [language.get_slice("_", 0), language].map(func(code: String) -> int:
		var path: String = translations.own.path_join(id_of(folder)).path_join(code + ".json")
		return FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0)


## Forgets a pack whose folder is about to be moved or deleted, and waits until its check has let go of the files: Windows doesn't move
## a folder while a file in it is open. A check that was stopped ends within moments.
func let_go_of(folder: String) -> void:
	if _known.has(folder):
		_give_up(_known[folder])
		_known.erase(folder)
	var until := Time.get_ticks_msec() + 1000
	for job in _ending:
		while job.folder == folder and not job.is_done() and Time.get_ticks_msec() < until:
			OS.delay_msec(1)


# Name, size and time of every file, never what is in them. The same limits as in reader.gd.
func _files_in(folder: String, deep: int, into: Array, size: Array) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.include_hidden = true
	for n in dir.get_files():
		if into.size() > 2000:
			return
		var path := folder.path_join(n)
		if dir.is_link(n):
			into.append([path, "link"])
			continue
		var bytes := FileAccess.get_size(path)
		into.append([path, bytes, FileAccess.get_modified_time(path)])
		if n.get_extension() == "json":
			size[0] += bytes
	for n in dir.get_directories():
		if into.size() > 2000:
			return
		into.append([folder.path_join(n), "folder"])
		if deep < 6 and not dir.is_link(n):
			_files_in(folder.path_join(n), deep + 1, into, size)


# Closes the packs that were used longest ago, but none that somebody waits for. Their entries stay, and a start checks them anew.
func _close_some() -> void:
	var open := _known.values().filter(func(k): return k.job != null and k.is == "done" and not k.first)
	open.sort_custom(func(a, b): return a.used > b.used)
	var sum := 0
	for i in open.size():
		sum += open[i].size
		if sum > MOST_KEPT and i > 0 and open[i].entries != null:
			_give_up(open[i])


## A pack for its texts and pictures. One that is checked already is taken as it is.
func reader_for(folder: String, absent := []) -> RefCounted:
	var job := checked({"folder": folder, "absent": absent})
	if job != null and job.good:
		return job.reader
	var reader = load_part.call("format/reader.gd").new()
	reader.words_list = words_list
	reader.absent = absent
	return reader if reader.open(folder) and _speak(reader) else null


## When a battle begins, so that the page can show what was played last, also if it was left before its end.
func began(id: String, scenario: String) -> bool:
	return _change(id, scenario, func(_p: Dictionary) -> void: pass)


## After a battle: how it ended.
## False if it couldn't be written down. What was there before is still there then.
## `level`: the difficulty, or "" if the scenario has only one.
## `helped`: Gods Eye View was used. Such a win counts, but its time is never a best one. `best` is 0 until there is one.
func remember(id: String, scenario: String, ending: String, won: bool, seconds: float, level := "", helped := false) -> bool:
	return _change(id, scenario, func(p: Dictionary) -> void:
		p.times = int(p.times) + 1
		if not ending in p.endings:
			p.endings.append(ending)
		if won:
			if LEVELS.find(level) > LEVELS.find(p.get("level", "")):
				p["level"] = level
			if not helped and (float(p.best) <= 0.0 or seconds < float(p.best)):
				p.best = seconds
			p.won = true
			p["won_at"] = p.last)


## An achievement, written down in the moment it is earned, so that it stays also if the battle is left. "new", "" if the player had
## it already or the scenario has none of this name, or "failed" if it couldn't be written down.
func earn(id: String, scenario: String, reader, achievement: String) -> String:
	if not _part_of(reader.scenarios.get(scenario), "achievements").has(achievement):
		return ""
	_read_progress()
	if _progress.get(id + "/" + scenario, {}).get("earned", {}).has(achievement):
		return ""
	var good := _change(id, scenario, func(p: Dictionary) -> void: p.get_or_add("earned", {})[achievement] = Time.get_unix_time_from_system())
	return "new" if good else "failed"


## For the closing screen, asked before `remember`: {best, before, new_best, endings: [{title, seen, new}]}.
## `best` is missing if it was never won without help from above, `before` if that wasn't so before this battle.
func record(id: String, scenario: String, reader, ending: String, won: bool, seconds: float, helped := false) -> Dictionary:
	_read_progress()
	var p: Dictionary = _progress.get(id + "/" + scenario, {"won": false, "best": 0.0, "endings": []})
	var out := {"new_best": false, "endings": []}
	var had: bool = p.won and float(p.best) > 0.0
	if had:
		out["before"] = float(p.best)
		out["best"] = float(p.best)
	if won and not helped:
		out["new_best"] = had and seconds < float(p.best)
		out["best"] = minf(seconds, float(p.best)) if had else seconds
	var s: Dictionary = reader.scenarios.get(scenario, {})
	var all := _endings(s, reader, p.endings + [ending])
	var names: Array = s.get("endings", {}).keys()
	for i in all.size():
		all[i]["new"] = names[i] == ending and not ending in p.endings
	out.endings = all
	return out


## The one that the scenario itself names to follow it, also if it was won before: {pack, scenario, title}. Empty if it names none
## that can be played.
func named_next(playing: Dictionary, reader, list: Array) -> Dictionary:
	var to: Variant = reader.scenarios.get(playing.scenario, {}).get("next")
	if not to is String or to == playing.scenario or not reader.scenarios.has(to):
		return {}
	for e in list:
		if e.pack == playing.pack and e.scenario == to and not e.problems.is_empty():
			return {}
	return {"pack": playing.pack, "scenario": to, "title": _title(reader, to)}


## The mission after this one: {pack, scenario, title}, in a campaign also {campaign, mission, remember} and perhaps "gone". Empty if there is none.
## In a campaign the maker says where each ending leads. Otherwise it is the one that the scenario names (`next`), or
## else the next one in the list that isn't won, from the same mod, or from ours after one of ours. `playing` is what `start` said, `list` what the page showed.
func next_mission(playing: Dictionary, reader, ending: String, won: bool, remember: Dictionary, list: Array, people := {}) -> Dictionary:
	var step: Dictionary = campaign().leads(playing, reader, ending, won, remember, people)
	if not step.is_empty():
		if step.to == "retry":
			return {}
		if step.to != "end":
			var scenario: String = campaign().scenario_of(reader, step.campaign, step.to)
			var out := {"pack": playing.pack, "scenario": scenario, "title": _title(reader, scenario), "campaign": step.campaign, "mission": step.to, "remember": remember.duplicate(true)}
			return out.merged({"gone": step.gone}) if step.has("gone") else out
		# Behind the end of a campaign comes something else, not a mission of the way that wasn't taken.
		list = list.filter(func(e: Dictionary) -> bool:
			return e.pack == playing.pack and e.scenario == playing.scenario or e.pack != playing.pack or e.get("chapter", {}).get("campaign", "") != reader.words(reader.campaigns[step.campaign].get("title", step.campaign)))
	if not won:
		return {}
	var named := named_next(playing, reader, list)
	if not named.is_empty():
		return named
	var at := -1
	for i in list.size():
		if list[i].pack == playing.pack and list[i].scenario == playing.scenario:
			at = i
	if at < 0:
		return {}
	for e in list.slice(at + 1):
		var together: bool = e.pack == playing.pack or e.get("ours", false) and list[at].get("ours", false)
		# Whoever plays alone isn't led into a mission for several.
		if together and (e.get("seats", 1) > 1) == (list[at].get("seats", 1) > 1) and e.problems.is_empty() and not e.get("progress", {}).get("won", false):
			return {"pack": e.pack, "scenario": e.scenario, "title": e.title}
	return {}


## What the closing screen says when a campaign has come to its end: {campaign (its title), found, all (endings of all its missions),
## unseen: [titles of missions never played]}. Empty if it goes on. Ask it before `remember`, like `record`.
func campaign_over(playing: Dictionary, reader, ending: String, won: bool, remember: Dictionary, people := {}) -> Dictionary:
	var step: Dictionary = campaign().leads(playing, reader, ending, won, remember, people)
	if step.get("to", "") != "end":
		return {}
	_read_progress()
	var out := {"campaign": reader.words(reader.campaigns[step.campaign].get("title", step.campaign)), "found": 0, "all": 0, "unseen": []}
	var counted := []
	for m in reader.campaigns[step.campaign].missions:
		var scenario: String = campaign().scenario_of(reader, step.campaign, m)
		if scenario == "" or scenario in counted:
			continue
		counted.append(scenario)
		var seen: Array = _progress.get(id_of(playing.pack) + "/" + scenario, {}).get("endings", []) + ([ending] if scenario == playing.scenario else [])
		if seen.is_empty():
			out.unseen.append(_title(reader, scenario))
		var endings := _endings(reader.scenarios[scenario], reader, seen)
		out.all += endings.size()
		out.found += endings.filter(func(e: Dictionary) -> bool: return e.seen).size()
	return out


func _title(reader, scenario: String) -> String:
	return reader.words(reader.scenarios[scenario].get("title", scenario))


## How far the player has come in the campaigns (campaign.gd).
func campaign() -> RefCounted:
	if _campaign == null:
		_campaign = load_part.call("format/campaign.gd").new()
		_campaign.load_part = load_part
		_campaign.file = campaign_file
	return _campaign


func _change(id: String, scenario: String, how: Callable) -> bool:
	_read_progress()
	var key := id + "/" + scenario
	var p: Dictionary = _progress.get(key, {"times": 0, "won": false, "best": 0.0, "endings": []})
	p["last"] = Time.get_unix_time_from_system()
	how.call(p)
	_progress[key] = p
	# The writer swaps the file only when the new one is whole, so a full disk doesn't cost what was there.
	return load_part.call("format/writer.gd").new().save_own(progress_file, _progress, _progress_is)


func _pack(place: Dictionary, installed: Array) -> Array:
	var k: Dictionary = _known[place.folder]
	if k.is == "done" and k.job != null:
		k.entries = _made_of(place, installed, k.job)
	if k.entries == null:
		return [_broken(place, [], "").merged({"checking": k.is, "problems": [NOT_CHECKED]}, true)]
	# The screens write into theirs why something didn't start.
	for e in k.entries:
		_where_from(e, place)
		# A pack that was closed: the battle in it may have been saved or deleted since.
		if k.is == "done" and saves != null and e.scenario != "":
			var now := _names_of(saves.all_of(id_of(place.folder), e.scenario))
			if now.is_empty():
				e.erase("saved")
			elif now != _names_of(e.get("saved", {}).get("all", [])):
				k.is = "waits"
	return k.entries.map(func(e): return e.duplicate() if k.is == "done" else e.merged({"checking": k.is, "problems": [NOT_CHECKED]}, true))


# The mods that a scenario names under `with_mods`. It may have mistakes.
static func _plays_along(s: Dictionary) -> Array:
	return s.with_mods.keys().slice(0, 8) if s.get("with_mods") is Dictionary else []


func _made_of(place: Dictionary, installed: Array, job: RefCounted) -> Array:
	var reader = job.reader
	var checker = job.checker
	if not job.good:
		return [_broken(place, reader.found)]
	# A mistake in one scenario doesn't stop the others. One outside of them stops the whole pack.
	var needs: Array = _shelf().card(place.folder).needs
	var newer: String = load_part.call("share/versions.gd").newer_box(reader)
	var lacks := needs.filter(func(id): return not id in installed)
	var out := []
	var broken: Array = reader.found.filter(func(f): return f.level == "error").map(func(f): return checker.scenario_of(f.file))
	for n in reader.scenarios:
		var s: Dictionary = reader.scenarios[n]
		var problems: Array = checker.stops(n).map(_told)
		if newer != "" and not problems.is_empty():
			problems = [_too_old(newer)]
		for id in lacks + _plays_along(s).filter(func(id): return not id in installed and not id in lacks):
			var page := page_number(reader, id)
			problems.append("It needs the mod \"%s\", which isn't there or is off." % id if page <= 0 else "It needs the mod \"%s\", which isn't there or is off. Its page: %s" % [id, address(page)])
		if problems.is_empty() and str(s.map.code).begins_with("NOT-CHOSEN"):
			problems.append("Nobody has chosen a map for it yet.")
		out.append(_entry(place, n, s, reader, problems, needs, not checker.stops(n).is_empty()))
		out.back()["lacks"] = lacks
		out.back()["page"] = page_number(reader, id_of(place.folder))
	var chapters: Dictionary = campaign().chapters(reader)
	for e in out:
		if chapters.has(e.scenario):
			e["chapter"] = chapters[e.scenario]
	var stands: Dictionary = campaign().where(id_of(place.folder), reader)
	for n in stands:
		for e in out:
			if e.scenario == stands[n].scenario:
				e["campaign"] = {"title": reader.words(reader.campaigns[n].get("title", n)), "last": stands[n].last}
	# One whose file can't be read at all is named, too.
	for n in broken:
		if n != "" and not reader.scenarios.has(n) and not out.any(func(e): return e.scenario == n):
			out.append(_broken(place, checker.stops(n), n))
	if out.is_empty():
		var left_out: Array = reader.found.filter(func(f): return f.level == "error" or checker.scenario_of(f.file) != "")
		return [_broken(place, left_out)] if not left_out.is_empty() else []
	return out


static func _told(f: Dictionary) -> String:
	return "%s: %s" % [f.file, f.text]


func _entry(place: Dictionary, n: String, s: Dictionary, reader, problems: Array, needs: Array, has_mistakes := false) -> Dictionary:
	var e := {"pack": place.folder, "scenario": n, "title": n, "about": "", "group": place.name, "mods": needs, "problems": problems}
	_where_from(e, place)
	for kind in ["mine", "ours"]:
		if place.get(kind, false):
			e[kind] = true
	if not problems.is_empty() and not _is_whole(s):
		return e
	# The page asks for all of this again whenever it comes to the front, and it's the same until a file, the mods or the language change.
	var known: Dictionary = _known[place.folder].get_or_add("says", {})
	if not known.has([place.name, n]):
		known[[place.name, n]] = _says_of(place, n, s, reader, not problems.is_empty())
	e.merge(known[[place.name, n]], true)
	var p: Dictionary = _progress.get(id_of(place.folder) + "/" + n, {})
	if not p.is_empty():
		e["progress"] = {"level": str(p.get("level", "")), "won": p.won, "times": int(p.times), "last": float(p.last) if p.get("last") is float else 0.0, "endings": _endings(s, reader, p.endings)}
		if p.won and float(p.best) > 0.0:     # neither a time in which it was lost is a best one, nor one with help from above
			e.progress["best"] = float(p.best)
	var achievements := _achievements(s, reader, p.get("earned", {}))
	if not achievements.is_empty():
		e["achievements"] = achievements
	var saved := saved_in(id_of(place.folder), n, reader, has_mistakes)
	if not saved.is_empty():
		e["saved"] = saved
		# Won since then, so hardly anybody wants to go on from there.
		if p.get("won_at") is float and saved.all.all(func(one: Dictionary) -> bool: return one.made < p.won_at):
			saved["before_win"] = true
	return e


# What the page says about a scenario, whatever the player has done in it.
func _says_of(place: Dictionary, n: String, s: Dictionary, reader, is_stopped: bool) -> Dictionary:
	var e := {}
	e.title = reader.words(s.get("title", n))
	e.about = reader.words(s.get("about", ""))
	if s.has("minutes"):
		e["minutes"] = int(s.minutes)
	if s.has("tried_with"):
		e["players"] = s.tried_with.filter(func(x): return x is float and x >= 1 and x < 100)
	e["seats"] = s.get("seats", {}).size()
	_tell_of_it(e, s, reader)
	if str(s.get("gods_eye", "yes")) in ["no", "[]"]:
		e["no_eye"] = true
	e["plan"] = plan_of(place.name + "/" + n, s, first_seat(s), reader.words)
	if is_stopped:
		e.plan.erase("map")             # nobody knows how much is in it
	elif e.seats > 1:
		var brings := _brings_of(s, reader)
		if not brings.is_empty():
			e["brings"] = brings
	e["levels"] = reader.levels(s).keys()
	e["levels_say"] = reader.levels_say(s)
	if reader.begins_on(s) != "":
		e["begins"] = reader.begins_on(s)
		e["which"] = id_of(place.folder) + "/" + n
	return e


# What the roles that somebody leads alone can bring: [{"value", "name", "now", "of": [{"answer", "name"}]}]
func _brings_of(s: Dictionary, reader) -> Array:
	var out := []
	for one in led_with(s, first_seat(s)):
		for choice in s.seats[one].get("choices", {}).values():
			if not out.any(func(c): return c.value == choice.value) and s.get("values", {}).get(choice.value) is Dictionary:
				out.append({"value": choice.value, "name": reader.words(choice.get("name", "")), "now": str(s["values"][choice.value].get("start", "")), "of": choice.of.keys().map(func(a): return {"answer": a, "name": reader.words(choice.of[a].get("name", a))})})
	return out


# For how many it is, their roles, and what the first of them has to do.
func _tell_of_it(e: Dictionary, s: Dictionary, reader) -> void:
	var on := {}                   # side -> how many can play on it
	var roles := []
	for seat in s.get("seats", {}).values():
		var side := str(seat.get("side", ""))
		if side != "":                    # who only leads from above plays against nobody
			on[side] = on.get(side, 0) + 1
		var name: String = reader.words(seat.get("name", ""))
		if name != "" and not roles.any(func(r): return r.name == name and r.side == side.capitalize()):
			roles.append({"name": name, "side": side.capitalize(), "leads": reader.words(seat.get("troops", ""))})
	e["versus"] = on.size() > 1
	if e.seats > 1:
		e["roles"] = roles
	if e.get("players", []).is_empty() and e.seats > 0:
		e["players"] = [maxi(1, on.size()), e.seats]
	var as_whom := _alone_as(s)
	if as_whom.size() > 1:
		e["alone_as"] = as_whom.map(func(n): return {"seat": n, "name": reader.words(s.seats[n].get("name", n))})
	if e.versus and _ai_leads(s, on.keys()):
		e["ai_leads"] = true
		e.players = [1] + e.players
	var side := str(s.get("seats", {}).get(first_seat(s), {}).get("side", ""))
	var goals: Array = s.get("goals", {}).values().filter(func(g): return is_open_goal(g, side) and g.has("text"))
	e["aims"] = goals.map(func(g): return {"text": reader.words(g.text), "optional": g.get("optional", false) == true})


## The battles of this scenario that were saved in the middle: {slot, time, changed, count, all}, or {}. The first three are of the
## newest one that can go on, or else of the newest. `changed`: the scenario isn't the same any more. `all`: [{slot, time, made, level,
## changed, people, for_lobby}], the newest first. `for_lobby`: a lobby can be opened from it. The list adds `before_win` if it was won
## after the last of them.
func saved_in(id: String, scenario: String, reader, has_mistakes := false) -> Dictionary:
	var all := []
	for note in saves.all_of(id, scenario) if saves != null else []:
		# With mistakes in it, nothing can go on from there, and only a scenario without any may be made ready for a battle.
		var fits: bool = not has_mistakes and saves.fits(note, reader.for_play(scenario, note.start.get("campaign", ""), note.start))
		all.append({"slot": note.slot, "time": note.clock, "made": note.made, "level": str(note.start.get("chosen", {}).get("difficulty", "")), "changed": not fits,
			"people": maxi(1, note.seats.size()), "for_lobby": fits and saves.is_for_lobby(note, reader.scenarios[scenario])})
	if all.is_empty():
		return {}
	var good := all.filter(func(one): return not one.changed)
	var first: Dictionary = all[0] if good.is_empty() else good[0]
	return {"slot": first.slot, "time": first.time, "changed": first.changed, "count": all.size(), "all": all}


# To notice that one came, went or was replaced.
static func _names_of(all: Array) -> Array:
	return all.map(func(one): return [one.slot, one.made])


## Every save for the page with all of them (`entries` in screens/saves_page.gd). `entries` as the Scenarios page has them.
func all_saves(entries: Array) -> Array:
	var whose := {}                # place -> [entry, what it says about this save]
	for e in entries:
		if e.scenario != "":
			for one in saves.slots(id_of(e.pack), e.scenario):
				whose[one] = [e, null]
			for one in e.get("saved", {}).get("all", []):
				whose[one.slot] = [e, one]
	var checking := entries.any(func(e): return e.has("checking") and e.scenario == "")
	var out := []
	for note in saves.all():
		var one := {"pack": "", "scenario": note.start.scenario, "slot": note.slot, "title": note.title if note.title != "" else note.start.scenario, "group": "",
			"time": note.clock, "made": note.made, "level": str(note.start.get("chosen", {}).get("difficulty", "")), "size": saves.size_of(note.slot), "people": maxi(1, note.seats.size())}
		out.append(one)
		if not whose.has(note.slot):
			one["why"] = "Its scenario is still being checked." if checking else "The scenario isn't there any more."
			continue
		var e: Dictionary = whose[note.slot][0]
		var its = whose[note.slot][1]
		one.pack = e.pack
		one.title = e.title
		one.group = e.group
		for n in ["plan", "picture"]:
			if e.has(n):
				one[n] = e[n]
		if e.has("checking"):
			one["why"] = "Its scenario is still being checked."
		elif its != null and its.changed:
			one["why"] = "The scenario was changed after this was saved, so its story can't go on from there."
		elif not e.get("problems", []).is_empty():
			one["why"] = e.problems[0]
		elif its == null:
			one["why"] = "Its scenario is still being checked."
		else:
			one["for_lobby"] = its.for_lobby
	return out


func _broken(place: Dictionary, found: Array, scenario := "") -> Dictionary:
	var e := {"pack": place.folder, "scenario": scenario, "title": scenario if scenario != "" else place.get("title", place.name), "about": "", "group": place.name, "mods": [],
		"problems": found.map(_told)}
	_where_from(e, place)
	return e


# Which version it is and by whom, and what can be done with it on the page.
func _where_from(e: Dictionary, place: Dictionary) -> void:
	for kind in ["received", "added"]:
		if place.has(kind):
			e[kind] = place[kind]
	if not place.get("ours", false):
		var card: Dictionary = _shelf().card(place.folder)
		e["version"] = card.version
		e["by"] = card.author


func _shelf() -> GDScript:
	return load_part.call("share/shelf.gd")


func _too_old(newer: String) -> String:
	return "It was made with The Scenario Box %s, and you have %s. Get the newest one, then it can be played." % [newer, words_list.get("box_version", "?")]


## The number of a mod's page on Nexus Mods, as the maker of the pack wrote it down. 0 if they didn't.
static func page_number(reader, id: String) -> int:
	var pages = reader.pack.get("pages")
	var n = pages.get(id) if pages is Dictionary else null
	return int(n) if n is float and n == floorf(n) and n >= 1 and n <= 9999999 else 0


static func address(page: int) -> String:
	return "nexusmods.com/defilade/mods/%d" % page


## A pack is known by the name of its folder, which is the id of its mod.
static func id_of(folder: String) -> String:
	return folder.trim_suffix("/").get_file()


# Whether the parts shown on the page have the right shape, in a scenario with mistakes.
static func _is_whole(s: Dictionary) -> bool:
	return s.get("title", "") is String and s.get("about", "") is String and s.get("minutes", 1.0) is float and s.get("tried_with", []) is Array \
		and ["places", "groups", "goals", "seats", "endings"].all(func(k): return s.get(k, {}) is Dictionary and s.get(k, {}).values().all(func(x): return x is Dictionary))


## The seat of somebody who plays alone, or "" if there is none. One that leads soldiers, if there is any.
static func first_seat(s: Dictionary) -> String:
	var seats: Dictionary = s.get("seats", {})
	for n in seats:
		if str(seats[n].get("side", "")) != "":
			return n
	return seats.keys()[0] if not seats.is_empty() else ""


# As whom somebody alone can play: as the first role, which leads the whole side, or as one that leads from above.
static func _alone_as(s: Dictionary) -> Array:
	var first := first_seat(s)
	return s.get("seats", {}).keys().filter(func(n: String) -> bool: return n == first or s.seats[n].has("gods_eye"))


## What the sketch of a scenario shows (screens/plan.gd). Only places that players may know before the battle: where they start,
## where their first goals are, and what the briefing speaks of. The others would give away where the enemy comes from.
## `words` makes a text of the file ready to show. With it the sketch has the names that stand on the map right away.
## `taken`: the roles that have a player. `leads` in the answer are the roles whose men this player leads.
static func plan_of(id: String, s: Dictionary, seat: String, words := Callable(), taken := []) -> Dictionary:
	var side := str(s.get("seats", {}).get(seat, {}).get("side", ""))
	var goals := _goal_places(s, side)
	var known := goals.duplicate()
	var groups := {}
	for n in s.get("groups", {}):
		if _is_usual(s.groups[n], s):
			groups[n] = s.groups[n]
	for g in groups.values():
		if str(g.get("side", "")) == side and not g.get("waits", false):
			known.append(g.get("at"))
	for b in s.briefing if s.get("briefing") is Array else []:
		if b is Dictionary:
			known.append_array(["look", "from", "to", "at"].map(func(k): return b.get(k)))
	var names := _names_at_start(s, side, seat, words) if words.is_valid() else {}
	known.append_array(names.keys())
	# Where a goal is and what a line speaks of has the name that its maker gave it.
	for n in goals + (s.briefing.map(func(b: Variant) -> Variant: return b.get("look") if b is Dictionary else null) if s.get("briefing") is Array else []) if words.is_valid() else []:
		var place: Variant = s.get("places", {}).get(n) if n is String and not names.has(n) else null
		if place is Dictionary and place.get("name") is String:
			_name_place(names, n, words.call(place.name))
	var places := {}
	for n in s.get("places", {}):
		if n in known:
			places[n] = s.places[n]
	return {"id": id, "places": places, "groups": groups, "side": side, "seat": seat, "goals": goals, "names": names, "leads": led_with(s, seat, taken), "map": s.get("map")}


## The roles whose men a player with this role leads: their own, and those of nobody that fall to them (`_who_has` in engine.gd).
static func led_with(s: Dictionary, seat: String, taken := []) -> Array:
	var seats: Dictionary = s.get("seats", {})
	return seats.keys().filter(func(one: String) -> bool:
		var seen := {}
		while one != "" and one != seat and not one in taken:
			seen[one] = true
			var next := str(seats[one].get("if_empty", ""))
			if next == "" or seen.has(next):         # also two that stand in for each other: whoever has the fewest groups
				var there := seats.keys().filter(func(other: String) -> bool: return (other == seat or other in taken) and seats[other].get("side", "") == seats[one].get("side", ""))
				var counts := there.map(func(other: String) -> int: return s.get("groups", {}).values().filter(func(g) -> bool: return g is Dictionary and g.get("seat") == other).size())
				next = "" if there.is_empty() else there[counts.find(counts.min())]
			one = next if seats.has(next) and not seen.has(next) else ""
		return one == seat and one != "")


const AT_ONCE := ["0:00", "0:01", "0:02", "0:03", "0:04", "0:05"]

# What this player reads on the map in the first seconds, whatever happens: {place: text}. Later words might give something away.
static func _names_at_start(s: Dictionary, side: String, seat: String, words: Callable) -> Dictionary:
	var out := {}
	# What the briefing writes at a place. Words on the map come second and count, because they are what the player finds there.
	for b in s.briefing if s.get("briefing") is Array else []:
		if b is Dictionary and b.has("draw") and not b.has("if") and b.get("at") is String and str(b.get("to", side)) in ["everyone", side, seat]:
			_name_place(out, b.at, words.call(b.get("text", "")))
	for event in s.events.values() if s.get("events") is Dictionary else []:
		if not event is Dictionary or event.has("if") or not event.get("when") is Dictionary or event.when.keys() != ["after"] or not str(event.when.after) in AT_ONCE:
			continue
		for step in event.do if event.get("do") is Array else []:
			if not step is Dictionary or not step.has("mark") or not step.get("place") is String or not str(step.get("to", side)) in ["everyone", side, seat]:
				continue
			_name_place(out, step.place, words.call(step.mark))
	return out


static func _name_place(names: Dictionary, place: String, text: String) -> void:
	if text != "" and not text.contains("{") and not text.contains("\n") and text.length() <= 40:
		names[place] = text


# Whether a group stands there on normal difficulty and with the usual picks.
static func _is_usual(g: Dictionary, s: Dictionary) -> bool:
	if not g.get("with") is Dictionary:
		return true
	for n in g.with:
		var value = s.values.get(n) if s.get("values") is Dictionary else null
		var usual = str(s.get("level", "normal")) if n == "difficulty" else value.get("start") if value is Dictionary else null
		if not usual in (g.with[n] if g.with[n] is Array else [g.with[n]]):
			return false
	return true


# Whether the scenario itself has the AI lead every side of players that nobody plays: an event waits for "no players there".
static func _ai_leads(s: Dictionary, sides: Array) -> bool:
	var asked := {}
	for event in s.events.values() if s.get("events") is Dictionary else []:
		if event is Dictionary and event.get("when") is Dictionary:
			for one in [event.when] + (event.when.all if event.when.get("all") is Array else []):
				if one is Dictionary and one.get("players") is String and one.get("at_most") is float and one.at_most == 0.0:
					asked[one.players] = true
	return sides.all(func(side: String) -> bool: return asked.has(side))


static func _goal_places(s: Dictionary, side: String) -> Array:
	return s.get("goals", {}).values().filter(func(g): return g.has("place") and is_open_goal(g, side)).map(func(g): return g.place)


## Whether players of this side know the goal from the start. The others come up during the battle.
static func is_open_goal(g: Dictionary, side: String) -> bool:
	return not g.get("waits", false) and not g.has("after") and str(g.get("side", side)) == side


func _endings(s: Dictionary, reader, seen: Array) -> Array:
	var out := []
	for n in s.get("endings", {}):
		out.append({"title": reader.words(s.endings[n].get("title", n)), "seen": n in seen})
	return out


## For the page: [{title, about, earned, secret}], those that were earned first. One that is a secret says nothing until then.
func _achievements(s: Dictionary, reader, earned: Dictionary) -> Array:
	var out := []
	var all := _part_of(s, "achievements")
	for n in all.keys().slice(0, reader.limit("achievements", 50)):
		if not all[n] is Dictionary:
			continue
		var one := {"title": reader.words(all[n].get("title", n)), "about": reader.words(all[n].get("about", "")), "earned": earned.has(n), "secret": str(all[n].get("secret")) == "true"}
		if one.secret and not one.earned:
			one.title = ""
			one.about = ""
		out.append(one)
	return out.filter(func(a: Dictionary) -> bool: return a.earned) + out.filter(func(a: Dictionary) -> bool: return not a.earned)


static func _part_of(s: Variant, part: String) -> Dictionary:
	return s[part] if s is Dictionary and s.get(part) is Dictionary else {}


## The mod.json in a folder, or {} if there is none, or none that can be used. It comes from a stranger like the rest of a pack.
static func mod_in(folder: String) -> Dictionary:
	var f := FileAccess.open(folder.path_join("mod.json"), FileAccess.READ)
	if f == null or f.get_length() > MOST_MOD:
		return {}
	var json := JSON.new()
	return json.data if json.parse(f.get_buffer(f.get_length()).get_string_from_utf8()) == OK and json.data is Dictionary else {}


## Lets a reader speak the player's language, as far as its pack does.
func _speak(reader) -> bool:
	reader.extra = {}
	reader.language = reader.main_language()                     # it may have spoken another one before
	for code in [language.get_slice("_", 0), language]:          # the closer one last, so that it counts
		if code in reader.texts:
			reader.language = code
		if translations != null:
			reader.extra.merge(translations.for_pack(id_of(reader.folder), code), true)
	return true


## Whether the player has ever come to the end of a scenario.
func has_played() -> bool:
	_read_progress()
	return _progress.values().any(func(p: Dictionary) -> bool: return p.times > 0)


func _read_progress() -> void:
	var was: Dictionary = load_part.call("format/writer.gd").own(progress_file)
	_progress = {}
	_progress_is = was.state
	for k in was.data:
		var p = was.data[k]
		if p is Dictionary and p.get("endings") is Array and typeof(p.get("won")) == TYPE_BOOL and p.get("times") is float and p.get("best") is float:
			if p.has("earned") and not p.earned is Dictionary:
				p.erase("earned")
			_progress[k] = p
