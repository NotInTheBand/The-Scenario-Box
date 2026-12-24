extends RefCounted
## Finds the scenarios there are, says what the Scenarios page shows about each, and keeps the player's progress.

const MOST_MOD := 65536             # bytes of a mod.json
const LEVELS := ["easy", "normal", "hard"]
const PROGRESS := "user://scenario_box/progress.json"

var load_part: Callable          # "format/reader.gd" -> script
var words_list := {}
var language := "en"                 # or such as "pt_br"
var translations: RefCounted         # language.gd, or null
var progress_file := PROGRESS

var saves: RefCounted            # saves.gd, for the battles saved in the middle
var campaign_file := "user://scenario_box/campaigns.json"

var _progress := {}
var _progress_is := "none"        # how the file was when it was read, see `own` in writer.gd
var _campaign: RefCounted


## `folders`: where packs may be, with the name of the mod: [{"folder", "name"}]. For a pack that came from
## another player also "absent", its voices and pictures, which may be missing, "title", and "received" for the page. For one that the
## player added in the game "added" ({"before"}, see share/shelf.gd). `installed`: ids of the mods that run.
func entries(folders: Array, installed: Array) -> Array:
	_read_progress()
	var out := []
	for place in folders:
		if FileAccess.file_exists(place.folder.path_join("pack.json")):
			out.append_array(_pack(place, installed))
	return out


func reader_for(folder: String, absent := []) -> RefCounted:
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
## `helped`: Gods Eye View was used. Such a win counts, but never beats an earlier time.
func remember(id: String, scenario: String, ending: String, won: bool, seconds: float, level := "", helped := false) -> bool:
	return _change(id, scenario, func(p: Dictionary) -> void:
		p.times = int(p.times) + 1
		if not ending in p.endings:
			p.endings.append(ending)
		if won:
			if LEVELS.find(level) > LEVELS.find(p.get("level", "")):
				p["level"] = level
			p.best = seconds if not p.won or seconds < float(p.best) and not helped else float(p.best)
			p.won = true)


## For the closing screen, asked before `remember`: {best, before, new_best, endings: [{title, seen, new}]}.
## `best` is missing if it was never won, `before` if it wasn't won before this battle.
func record(id: String, scenario: String, reader, ending: String, won: bool, seconds: float, helped := false) -> Dictionary:
	_read_progress()
	var p: Dictionary = _progress.get(id + "/" + scenario, {"won": false, "best": 0.0, "endings": []})
	var out := {"new_best": false, "endings": []}
	if p.won:
		out["before"] = float(p.best)
		out["best"] = float(p.best)
	if won and not (helped and p.won):
		out["new_best"] = p.won and seconds < float(p.best)
		out["best"] = minf(seconds, float(p.best)) if p.won else seconds
	var s: Dictionary = reader.scenarios.get(scenario, {})
	var all := _endings(s, reader, p.endings + [ending])
	var names: Array = s.get("endings", {}).keys()
	for i in all.size():
		all[i]["new"] = names[i] == ending and not ending in p.endings
	out.endings = all
	return out


## The mission after this one: {pack, scenario, title}, in a campaign also {campaign, mission, remember} and perhaps "gone". Empty if there is none.
## In a campaign the maker says where each ending leads. Otherwise it is the next one in the list that isn't won, from the
## same mod, or from ours after one of ours. `playing` is what `start` said, `list` what the page showed.
func next_mission(playing: Dictionary, reader, ending: String, won: bool, remember: Dictionary, list: Array, people := {}) -> Dictionary:
	var step: Dictionary = campaign().leads(playing, reader, ending, won, remember, people)
	if not step.is_empty():
		if step.to in ["end", "retry"]:
			return {}
		var scenario: String = campaign().scenario_of(reader, step.campaign, step.to)
		var out := {"pack": playing.pack, "scenario": scenario, "title": _title(reader, scenario), "campaign": step.campaign, "mission": step.to, "remember": remember.duplicate(true)}
		return out.merged({"gone": step.gone}) if step.has("gone") else out
	if not won:
		return {}
	var at := -1
	for i in list.size():
		if list[i].pack == playing.pack and list[i].scenario == playing.scenario:
			at = i
	if at < 0:
		return {}
	for e in list.slice(at + 1):
		var together: bool = e.pack == playing.pack or e.get("ours", false) and list[at].get("ours", false)
		if together and e.problems.is_empty() and not e.get("progress", {}).get("won", false):
			return {"pack": e.pack, "scenario": e.scenario, "title": e.title}
	return {}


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
	var reader = load_part.call("format/reader.gd").new()
	reader.words_list = words_list
	var checker = load_part.call("format/checker.gd").new()
	reader.absent = place.get("absent", [])
	if not reader.open(place.folder):
		return [_broken(place, reader.found)]
	_speak(reader)
	checker.setup(reader, load_part)
	checker.check()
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
		for id in lacks:
			var page := page_number(reader, id)
			problems.append("It needs the mod \"%s\", which isn't there or is off." % id if page <= 0 else "It needs the mod \"%s\", which isn't there or is off. Its page: %s" % [id, address(page)])
		if problems.is_empty() and str(s.map.code).begins_with("NOT-CHOSEN"):
			problems.append("Nobody has chosen a map for it yet.")
		out.append(_entry(place, n, s, reader, problems, needs))
		out.back()["lacks"] = lacks
		out.back()["page"] = page_number(reader, id_of(place.folder))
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


func _entry(place: Dictionary, n: String, s: Dictionary, reader, problems: Array, needs: Array) -> Dictionary:
	var e := {"pack": place.folder, "scenario": n, "title": n, "about": "", "group": place.name, "mods": needs, "problems": problems}
	_where_from(e, place)
	for kind in ["mine", "ours"]:
		if place.get(kind, false):
			e[kind] = true
	if not problems.is_empty() and not _is_whole(s):
		return e
	e.title = reader.words(s.get("title", n))
	e.about = reader.words(s.get("about", ""))
	if s.has("minutes"):
		e["minutes"] = int(s.minutes)
	if s.has("tried_with"):
		e["players"] = s.tried_with.filter(func(x): return x is float and x >= 1 and x < 100)
	e["seats"] = s.get("seats", {}).size()
	if str(s.get("gods_eye", "yes")) in ["no", "[]"]:
		e["no_eye"] = true
	e["plan"] = plan_of(place.name + "/" + n, s, first_seat(s))
	var p: Dictionary = _progress.get(id_of(place.folder) + "/" + n, {})
	e["levels"] = reader.levels(s).keys()
	if not p.is_empty():
		e["progress"] = {"level": str(p.get("level", "")), "won": p.won, "times": int(p.times), "best": float(p.best), "last": float(p.last) if p.get("last") is float else 0.0, "endings": _endings(s, reader, p.endings)}
	var saved := saved_in(id_of(place.folder), n, reader)
	if not saved.is_empty():
		e["saved"] = saved
	return e


## The battle of this scenario that was saved in the middle: {time, changed}, or {}. `changed`: the scenario isn't the same any more.
func saved_in(id: String, scenario: String, reader) -> Dictionary:
	var note: Dictionary = saves.about(id, scenario) if saves != null else {}
	if note.is_empty():
		return {}
	return {"time": note.clock, "changed": not saves.fits(note, reader.for_play(scenario, note.start.get("campaign", ""), note.start))}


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


## The seat of somebody who plays alone, or "" if there is none.
static func first_seat(s: Dictionary) -> String:
	return s.get("seats", {}).keys()[0] if not s.get("seats", {}).is_empty() else ""


## What the sketch of a scenario shows (screens/plan.gd). Only places that players may know before the battle: where they start,
## where their first goals are, and what the briefing speaks of. The others would give away where the enemy comes from.
static func plan_of(id: String, s: Dictionary, seat: String) -> Dictionary:
	var side := str(s.get("seats", {}).get(seat, {}).get("side", ""))
	var goals := _goal_places(s, side)
	var known := goals.duplicate()
	for g in s.get("groups", {}).values():
		if str(g.get("side", "")) == side and not g.get("waits", false):
			known.append(g.get("at"))
	for b in s.briefing if s.get("briefing") is Array else []:
		if b is Dictionary:
			known.append_array(["look", "from", "to", "at"].map(func(k): return b.get(k)))
	var places := {}
	for n in s.get("places", {}):
		if n in known:
			places[n] = s.places[n]
	return {"id": id, "places": places, "groups": s.get("groups", {}), "side": side, "goals": goals}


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
	for code in [language.get_slice("_", 0), language]:          # the closer one last, so that it counts
		if code in reader.texts:
			reader.language = code
		if translations != null:
			reader.extra.merge(translations.for_pack(id_of(reader.folder), code), true)
	return true


func _read_progress() -> void:
	var was: Dictionary = load_part.call("format/writer.gd").own(progress_file)
	_progress = {}
	_progress_is = was.state
	for k in was.data:
		var p = was.data[k]
		if p is Dictionary and p.get("endings") is Array and typeof(p.get("won")) == TYPE_BOOL and p.get("times") is float and p.get("best") is float:
			_progress[k] = p
