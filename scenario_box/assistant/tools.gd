extends RefCounted
## What an assistant can do with the mission that is open in the editor. `link.gd` brings the asks and takes the answers.
## tools.json describes the same tools to the assistant, so change both together.
##
## Every change goes through the window's `edits`, as the maker's own do. An ask is treated like a stranger's file:
## only parts that the checker knows, no paths, and limits on everything.

const MOST_CHANGES := 200
const MOST_LINES := 220
const MOST_MADE := 400
const MOST_LETTERS := 60000
const SMALL := {"version": 1, "title": 1, "about": 1, "minutes": 1}     # parts that every mission has

var window: CanvasLayer
var words_list := {}
var load_part: Callable
var guide := ""                 # assistant-guide.md

var made := []                  # what the assistant did: [{"step", "what", "ids", "wish", "request", "left"}], the same request number for one wish
var marks := {}                 # what it did for the wish under way and nobody has looked at yet: {id: "new" | "changed"}
var gone := {}                  # and what it took out: {id: where it was}
var newest := []                # ids of its last change
var changing := false           # it is changing something right now
var unseen := {}                # ids that the maker changed since the assistant looked
var unfinished := {}            # ids of triggers whose script the maker is writing just now. Set by the window
var pins := []                  # [{"name", "at": Vector2, "when": seconds}]
var clicked := {}               # {"at": Vector2, "when": seconds}
var picture: Callable           # called with (area: Rect2), gives a path or "". Set by link.gd

var _taken := []                # what the maker took back with a button, until the assistant hears of it
var _wish := ""
var _request := 0
var _parts := {}                # name -> fields, for the parts with named entries
var _single := []               # parts that aren't lists of named entries
var _checked := {}              # {"of": number of the last step, "found": [...]}

var desk: RefCounted:
	get: return window.desk
var edits: RefCounted:
	get: return window.desk.edits
var map_data: RefCounted:
	get: return window.desk.map_data


func setup(the_window: CanvasLayer, the_words: Dictionary, the_load: Callable) -> void:
	window = the_window
	words_list = the_words
	load_part = the_load
	var known: Dictionary = load_part.call("format/checker.gd").get_script_constant_map()
	for part in map_data_script().SCENARIO_LAYERS:
		_parts[part] = known.PARTS.get(part, [])
	_single = known.TOP.filter(func(n: String) -> bool: return not _parts.has(n) and not n in ["format", "map"])


func map_data_script() -> Dictionary:
	return load_part.call("format/map_data.gd").get_script_constant_map()


## A new mission is open: nothing of the last one counts any more.
func begin() -> void:
	made = []
	_taken = []
	keep_all()
	unseen = {}
	pins = []
	clicked = {}
	_checked = {}


func maker_changed(ids: Array) -> void:
	_checked = {}
	if changing:
		return
	for id in ids:
		# A whole part of named entries can't be read or changed at once, so its entries count.
		for one in _table(edits.scenario.get(id)).keys().map(func(n: Variant) -> String: return "%s.%s" % [id, n]) if _parts.has(str(id)) else [str(id)]:
			unseen[one] = true
			marks.erase(one)
			gone.erase(one)


## {"ok", "text"} and perhaps "picture", a path.
func use(tool: String, with: Dictionary) -> Dictionary:
	if tool == "words":               # also where no editor is open: commander.gd
		return _words(with)
	if edits == null:
		return _no("No mission is open in the editor. Ask your person to open one, or to make a new one.")
	match tool:
		"look": return _look()
		"read": return _read(with)
		"ground": return _ground(with)
		"picture": return await _picture(with)
		"change": return _change(with)
		"take_back": return _take_back(with)
		"try": return _try(with)
		"show": return _show(with)
	return _no("There is no tool called \"%s\". There are: look, read, ground, picture, change, take_back, try, show, words." % tool.left(40))


# --- Looking

func _look() -> Dictionary:
	var s: Dictionary = edits.scenario
	var out := ["Mission \"%s\"%s." % [_said(s.get("title")), "" if window.is_saved() else ", with changes that aren't saved yet"]]
	for key in ["about", "minutes", "ends_by", "wiped_out", "stages", "needs"]:
		if s.has(key):
			out.append("%s: %s" % [key, _short(s[key], 300)])
	out.append_array(_maker())
	out.append_array(_pointing())
	out.append("")
	out.append("THE MAP")
	var map: Dictionary = _table(s.get("map"))
	var half: float = map_data.half_of(map, desk.survey)
	out.append("Code %s%s. x grows to the east, z to the south." % [_short(map.get("code", ""), 80), ", from %d to %d in both directions" % [-half, half] if half > 0.0 else ", size not known"])
	if map_data.is_dusk(map.get("code")):
		out.append("It is dusk there. It never gets darker than that.")
	var g := _make_ground()
	if desk.survey.is_empty():
		out.append("The editor doesn't know the land of this map yet, only what was drawn here.")
	else:
		out.append_array(_good_for(g))
	var land := map_data.land(map, desk.survey) as Dictionary
	for n in land.towns:
		var town := _table(land.towns[n])
		if map_data.is_point(town.get("at")):
			out.append("- town %s at %s, radius %d" % [g.name_of(n, town), _pair(map_data.point(town.at)), roundi(map_data.width_of("country.towns", town) * 0.5)])
	for layer in ["roads", "rivers"]:
		for n in land[layer]:
			var line: PackedVector2Array = map_data.points_of("country." + layer, _table(land[layer][n]))
			if line.size() > 1:
				out.append("- country.%s.%s from %s to %s" % [layer, n, g.spot(line[0]), g.spot(line[-1])])
	for layer in ["woods", "plateaus", "hills", "lakes", "fields"]:
		for n in land[layer]:
			var box: Rect2 = map_data.bounds_of("country." + layer, _table(land[layer][n]))
			if box.has_area():
				out.append("- country.%s.%s, %d x %d m around %s" % [layer, n, roundi(box.size.x), roundi(box.size.y), _pair(box.get_center())])
	if not desk.survey.is_empty():
		out.append("Houses: %d, bridges: %d. Ask `ground` for what lies around a spot." % [_list(desk.survey.get("houses")).size(), _list(desk.survey.get("bridges")).size()])
	var upon: Array = map_data.told({"map": map}).filter(func(t: Dictionary) -> bool: return not t.id.begins_with("country."))
	for t in upon.slice(0, 60):
		out.append("- " + t.text)
	if upon.size() > 60:
		out.append("- and %d more works, buildings and craters" % (upon.size() - 60))
	for part in _parts:
		_part_lines(out, s, part, g)
	var lists := _table(s.get("lists"))
	if not lists.is_empty():
		out.append("")
		out.append("LISTS OF GROUPS")
		for n in lists:
			out.append("- lists.%s: %s" % [n, _short(lists[n], 260)])
	if s.has("briefing"):
		out.append("")
		out.append("BRIEFING: %d lines and drawings" % _list(s.briefing).size())
	var found := _found()
	out.append("")
	out.append("WHAT IS WRONG" if not found.is_empty() else "WHAT IS WRONG: nothing that the checker knows of.")
	for f in found.slice(0, 40):
		out.append("- " + _finding(f))
	if found.size() > 40:
		out.append("- and %d more" % (found.size() - 40))
	return _yes(_lines(out, MOST_LINES * 2))


# The same that the maker sees as "Good for", so that both speak of the same bridge.
func _good_for(g: RefCounted) -> Array:
	var out := []
	for one in desk.what_for():
		var text: String = {"bridge": "holding a bridge: only {count} over the water", "crossing": "holding a crossing: only {count} bridges and fords over the water",
			"ambush": "an ambush on a road that runs along a wood for {metres} m", "town": "fighting from house to house in {town}, {houses} houses",
			"open": "tanks and long shots: only {percent} % wood", "wooded": "small patrols: {percent} % wood", "high": "storming high ground, {metres} m across, with ramps as the only ways up"}.get(one.what, "")
		if text != "":
			text = text.format(one.merged({"town": _said(one.get("town", ""))}, true))
			out.append("- good for " + text + (", one of them at " if one.get("count", 1) > 1 else ", at ") + g.spot(one.at) if one.has("at") else "- good for " + text)
	return out


func _part_lines(out: Array, s: Dictionary, part: String, g: RefCounted) -> void:
	var all := _table(s.get(part))
	if part == "people":
		all = window.files.people().merged(all, true)
	if all.is_empty():
		return
	out.append("")
	out.append(part.to_upper())
	for n in all.keys().slice(0, 80):
		var e := _table(all[n])
		var text := ""
		match part:
			"places":
				var line: PackedVector2Array = map_data.points_of("places", e)
				if line.is_empty():
					text = "without a position"
				elif e.has("path"):
					text = "path of %d m from %s to %s" % [roundi(map_data.length_of(line)), g.spot(line[0]), g.spot(line[-1])]
				else:
					text = "%s, radius %s" % [g.spot(line[0]), str(e.get("radius", 30))]
			"people":
				text = _short(e, 200) + (" (from pack.json, so it can't be changed here)" if not _table(s.get("people")).has(n) else "")
			_:
				text = _short(e, 260)
		out.append("- %s.%s: %s" % [part, n, text])
	if all.size() > 80:
		out.append("- and %d more" % (all.size() - 80))


# What the maker did since the last look. Whatever is told here in full counts as seen.
func _maker() -> Array:
	var out := _taken
	_taken = []
	for one in made:
		if not edits.has_step(one.step) and not one.get("told_gone", false):
			one["told_gone"] = true
			out.append("Your person took back your step %d: %s" % [one.step, one.what])
	var ids := unseen.keys().filter(func(id: String) -> bool: return not _way(id).is_empty())
	if not ids.is_empty():
		out.append("Changed by your person since you last looked:")
		for id in ids.slice(0, 12):
			out.append(_told(id, 300))
		if ids.size() > 12:
			out.append("- and, to be read before you change them: " + ", ".join(ids.slice(12, 60)))
	return out


# How something is now. It counts as seen only if all of it was told.
func _told(id: String, most: int) -> String:
	var now = _value(id)
	if now == null or _json(now).length() <= most:
		unseen.erase(id)
		return "- %s %s" % [id, "is gone" if now == null else "is now " + _json(now)]
	return "- %s is now %s This is cut, so `read` it before you change it." % [id, _short(now, most)]


func _pointing() -> Array:
	var g := _make_ground()
	var now := Time.get_ticks_msec() / 1000.0
	var out := ["", "WHAT YOUR PERSON MEANS BY \"HERE\" AND \"THESE\""]
	for pin in pins:
		out.append("- pin %s, set %s ago: %s" % [pin.name, _ago(now - pin.when), g.spot(pin.at)])
	if not desk.chosen.is_empty():
		out.append("- chosen now: " + ", ".join(desk.chosen.slice(0, 30)) + (" and %d more" % (desk.chosen.size() - 30) if desk.chosen.size() > 30 else ""))
	if not clicked.is_empty():
		out.append("- last click on the map, %s ago: %s" % [_ago(now - clicked.when), g.spot(clicked.at)])
	if window.mode == "map":
		var seen: Rect2 = window.view.seen()
		out.append("- the part of the map in their window: from %s to %s, middle %s" % [_pair(seen.position), _pair(seen.end), g.spot(seen.get_center())])
	return out


func _read(with: Dictionary) -> Dictionary:
	var ids = with.get("ids")
	if ids is String:
		ids = [ids]
	if not ids is Array or ids.is_empty():
		return _no("Say what to read: {\"ids\": [\"groups.guard\", \"events\"]}. A name alone gives the whole part. Parts: %s." % ", ".join(_all_parts()))
	if with.get("script") is bool and with.script:
		return _read_script(ids)
	var out := []
	for id in ids.slice(0, 60):
		if id is String and id == "voices":
			out.append_array(_spoken())
			continue
		if id is String and id == "media":
			out.append_array(_media())
			continue
		var value = null
		if id is String:
			value = _table(edits.scenario.get(id)) if _parts.has(id) else (_value(id) if not _way(id).is_empty() else null)
			if value == null and id in map_data.layers():
				value = {}
				for one in desk.ids(id):
					value[desk.name_of(one)] = desk.entry(one)
		if value == null:
			out.append("%s: there is nothing here.%s" % [str(id).left(80), _near_id(str(id))])
			continue
		for other in unseen.keys():
			if other == id or other.begins_with(id + "."):
				unseen.erase(other)
		out.append("%s: %s" % [id, _json(value)])
	return _yes(_lines(out, 4000))


# Every line that somebody can record, and what its file is called. Files come in by the maker's hand only.
func _spoken() -> Array:
	var tab: RefCounted = window._mission_sheet.media.tab("voices")
	var said: Dictionary = tab.noted().said
	var out := ["voices: every line that can be recorded. `file` is the name a recording needs (.mp3 or .wav). Your person drops the files onto the editor, and each finds its line. `clip`: missing, there, changed (the recording says something else by now) or quiet (it needs none)."]
	for l in tab.lines():
		out.append(_json({"file": tab._lines.file_of(l), "who": tab.who_says(l), "how": l.by if l.by is String else "", "clip": tab._lines.state(l, said), "text": l.text}))
	return out


# The sounds and pictures of the pack, for music, sounds around and faces. Only the maker brings some in, the ready-made ones, too.
func _media() -> Array:
	var all: Array = window.files.media()
	var ready: Array = window._mission_sheet.media.tab("around").ready_ones()
	var out := ["media: %d sounds and pictures of this mission's pack. Name them as they stand here. Only your person can add some, under Sounds and faces: their own files%s." % [
		all.size(), ", or a ready-made one (%s) with New sound under Sounds around" % ", ".join(ready) if not ready.is_empty() else ""]]
	for f in all.slice(0, 400):
		out.append("- %s%s" % [f.file, ", %.1f seconds" % f.seconds if f.sound else ", %d x %d" % [f.size.x, f.size.y]])
	if all.size() > 400:
		out.append("- and %d more" % (all.size() - 400))
	return out


func _read_script(ids: Array) -> Dictionary:
	var parts := {}
	for id in ids.slice(0, 200):
		var way := _way(id) if id is String else []
		if id is String and id in ["events", "own_steps", "values"]:
			parts[id] = _table(edits.scenario.get(id)).duplicate()
			for n in parts[id]:
				unseen.erase("%s.%s" % [id, n])
			continue
		if way.size() != 2 or not way[0] in ["events", "own_steps", "values"]:
			return _no("Only events, own_steps and values can be read as a script. For %s leave \"script\" out." % str(id).left(80))
		if _value(id) == null:
			return _no("%s: there is nothing here.%s" % [id, _near_id(id)])
		unseen.erase(id)
		if not parts.has(way[0]):
			parts[way[0]] = {}
		parts[way[0]][way[1]] = _value(id)
	if parts.values().all(func(p: Dictionary) -> bool: return p.is_empty()):
		return _yes("-- There is nothing here yet.")
	var script := _script_reader()
	if parts.has("own_steps"):
		parts.own_steps = script.with_blanks(parts.own_steps)
	return _yes(_lines(Array(script.write(parts).split("\n")), 4000))


func _ground(with: Dictionary) -> Dictionary:
	var g := _make_ground()
	var at = _spot(with.get("at"))
	if not at is Vector2:
		return _no(at)
	var out := []
	if with.has("to"):
		var to = _spot(with.to)
		if not to is Vector2:
			return _no(to)
		out.append(g.sees(at, to))
		out.append(g.sees(to, at))
	else:
		var reach := clampf(_number(with.get("reach"), 150.0), 5.0, g.MOST_FAR)
		out = g.around(at, reach)
		if with.get("view") is bool and with.view:
			out.append_array(g.view(at, maxf(reach, 300.0)))
	if desk.survey.is_empty():
		out.append("The editor doesn't know this map's own land yet, so only what was drawn is counted.")
	out.append("This comes from the plan. Hedges, the map's own walls and fences, single trees, smoke and the lie of the ground aren't in it.")
	return _yes("\n".join(out))


func _picture(with: Dictionary) -> Dictionary:
	var area: Rect2 = window.view.whole()
	if with.has("at"):
		var at = _spot(with.at)
		if not at is Vector2:
			return _no(at)
		var wide := clampf(_number(with.get("wide"), 400.0), 40.0, 3000.0)
		area = Rect2(at - Vector2(wide, wide * 0.75) * 0.5, Vector2(wide, wide * 0.75))
	var path: String = await picture.call(area)
	if path == "":
		return _no("No picture could be made here. Use `look` and `ground` instead.")
	return {"ok": true, "picture": path, "text": "The plan from %s to %s, north is up. Groups are flags with their name, arrows are their first orders, what you changed last glows." % [_pair(area.position), _pair(area.end)]}


# --- Changing

func _change(with: Dictionary) -> Dictionary:
	var what := str(with.get("what", "")).strip_edges().left(120) if with.get("what") is String else ""
	if what == "":
		return _no("Say in \"what\", in a few words your person will read, what this change is for: \"Commander Riker and his guard at the mill\".")
	var todo = with.get("do")
	if not todo is Array or todo.is_empty():
		return _no("\"do\" is a list of changes, such as [{\"put\": \"places.mill\", \"as\": {\"at\": [120, -340], \"radius\": 40}}].")
	if todo.size() > MOST_CHANGES:
		return _no("These are %d changes, at most %d go into one step. Split them." % [todo.size(), MOST_CHANGES])
	var lines := {}                 # spot -> line, of what came as a script
	todo = todo.duplicate()
	for i in range(todo.size() - 1, -1, -1):
		if todo[i] is Dictionary and todo[i].has("script"):
			var got := _from_script(todo[i])
			if got.has("wrong"):
				return _no("Nothing was changed. The script in do[%d]:\n%s" % [i, got.wrong])
			lines.merge(got.lines)
			todo.remove_at(i)
			for j in got.puts.size():
				todo.insert(i + j, got.puts[j])
	for one in todo:
		for id in _touched(one) + _naming(one):
			if unfinished.has(id):
				return _no("Nothing was changed. Your person is writing the script of %s just now. Ask them to finish it first." % id)
	# Nobody's work is written over unseen.
	var newer := []
	for one in todo:
		for id in _touched(one):
			for other in unseen:
				# "lists" as a whole holds "lists.trucks".
				if (other == id or other.begins_with(id + ".") or id.begins_with(other + ".")) and not other in newer:
					newer.append(other)
	if not newer.is_empty():
		var out := ["Nothing was changed. Your person changed these since you last looked, so look at them and send your change again:"]
		for id in newer:
			out.append(_told(id, 2000))
		return _no("\n".join(out))
	var before := {}
	for f in _found():
		if f.level == "error":
			before[_finding(f)] = true
	changing = true
	var wish: String = with.wish.strip_edges().left(400) if with.get("wish") is String else ""
	var request := _request
	if made.is_empty() or wish == "" or wish != _wish:
		_request += 1
	var there := _all_ids()
	var spots := {}
	for one in todo:
		for id in _touched(one):
			var spot: Rect2 = spots_of([id])
			if spot.has_area():
				spots[id] = spot.get_center()
	_wish = wish
	var held: Dictionary = window.desk.held_steps()
	edits.begin("%s: %s" % [window.helper_name, what], "claude", _request)
	var ids := []
	var wrong := ""
	for i in todo.size():
		wrong = _do(todo[i], ids)
		if wrong != "":
			wrong = "Nothing was changed. do[%d]: %s" % [i, wrong]
			break
	_checked = {}
	var found := []
	if wrong == "":
		wrong = window.files.wrong_shape(edits.scenario)
		if wrong != "":
			wrong = "Nothing was changed. " + wrong
	if wrong == "":
		found = _found()
		var new: Array = found.filter(func(f: Dictionary) -> bool: return f.level == "error" and not before.has(_finding(f)))
		if not new.is_empty() and with.get("unfinished") != true:
			wrong = "Nothing was changed, because this would bring in new errors. Mend them and send all of it again. If the rest comes with your next change, add \"unfinished\": true.\n" \
				+ "\n".join(new.slice(0, 25).map(func(f: Dictionary) -> String: return "- " + _finding(f) + _line_of(f, lines)))
	if wrong != "":
		edits.cancel()
		_checked = {}
		changing = false
		return _no(wrong)
	var last: int = edits.last_step()
	edits.finish()
	changing = false
	_checked = {}
	if edits.last_step() == last:
		return _yes("It was like this already, so nothing changed.")
	window.desk.follow_steps(held)
	if request != _request:
		keep_all()
	var how := {}
	var now := _all_ids()
	for id in ids:
		if now.has(id):
			how[id] = "changed" if there.has(id) else "new"
			gone.erase(id)
			if marks.get(id) != "new":
				marks[id] = how[id]
		elif there.has(id):
			how[id] = "gone"
			marks.erase(id)
			if spots.has(id):
				gone[id] = spots[id]
	newest = ids
	made.append({"step": edits.last_step(), "what": what, "ids": ids, "how": how, "wish": wish, "request": _request, "left": clampi(int(_number(with.get("left"), 0.0)), 0, 99)})
	while made.size() > MOST_MADE:
		made.pop_front()
	window.helper_changed(ids, what)
	var out := ["Done, as step %d: %s. Your person sees it now and can undo it. It isn't saved until they press Save." % [edits.last_step(), what]]
	var outside := ids.filter(_is_outside)
	if not outside.is_empty():
		out.append("These lie outside the map, so they are probably in the wrong spot: %s." % ", ".join(outside))
	var left := found.filter(func(f: Dictionary) -> bool: return f.level != "note")
	if not left.is_empty():
		out.append("What the checker says now:")
		for f in left.slice(0, 25):
			out.append("- " + _finding(f))
	return _yes("\n".join(out))


## The maker has seen it: the marks go, and nothing else changes.
func keep_all() -> void:
	marks = {}
	gone = {}
	newest = []


func _all_ids() -> Dictionary:
	var out := {}
	for id in edits.ids():
		out[id] = true
	for part in _parts:
		for n in _table(edits.scenario.get(part)):
			out["%s.%s" % [part, n]] = true
	return out


## A script becomes one "put" for each entry in it. What isn't in it stays as it is.
func _from_script(one: Dictionary) -> Dictionary:
	if one.size() > 1 and not (one.size() == 2 and one.has("note")):
		return {"wrong": "\"script\" stands alone: {\"script\": \"event(...)\"}."}
	if not one.script is String or one.script.strip_edges() == "":
		return {"wrong": "\"script\" is the text of one or more triggers."}
	var got: Dictionary = _script_reader().read(one.script)
	if not got.found.is_empty():
		return {"wrong": "\n".join(got.found.slice(0, 20).map(func(f: Dictionary) -> String:
			return "- line %d: %s%s" % [f.line, f.text, " " + str(f.fix) if str(f.get("fix", "")) != "" else ""]))}
	var puts := []
	for part in ["values", "own_steps", "events"]:
		for n in got[part]:
			puts.append({"put": "%s.%s" % [part, n], "as": got[part][n]})
	if puts.is_empty():
		return {"wrong": "There is no trigger in it. It begins with event(\"name\", { when = ..., run = function(e) ... end })."}
	return {"puts": puts, "lines": got.lines}


func _script_reader() -> RefCounted:
	var made_one: RefCounted = load_part.call("format/script.gd").new()
	made_one.setup(words_list)
	made_one.know(edits.scenario, window.files.as_pack(edits.scenario).remembered(window.files.check_name()))
	return made_one


# "events.alarm.do[0].place" is on the line of the nearest thing around it that has one.
func _line_of(f: Dictionary, lines: Dictionary) -> String:
	var spot := str(f.get("where", "")).replace("[", ".").replace("]", "")
	while spot != "":
		if lines.has(spot):
			return " (line %d of your script)" % lines[spot]
		spot = spot.left(maxi(spot.rfind("."), 0))
	return ""


## The ids that a change is about. Whatever isn't right about it is found later.
func _touched(one: Variant) -> Array:
	var out := []
	if one is Dictionary:
		for key in ["put", "set", "drop", "move", "turn", "rename"]:
			for id in one.get(key) if one.get(key) is Array else [one.get(key)]:
				if id is String:
					out.append(id)
	return out


# A new name is written into everything that names the thing.
func _naming(one: Variant) -> Array:
	return edits.used_by(one.rename).map(func(m: Dictionary) -> String: return m.id) if one is Dictionary and one.get("rename") is String else []


# Gives what is wrong with it, "" when it is done.
func _do(one: Variant, ids: Array) -> String:
	if not one is Dictionary:
		return "A change is written like {\"put\": \"places.mill\", \"as\": {...}}."
	for many in ["build", "ruin", "clear"]:
		if one.has(many):
			return _build(one, ids) if many == "build" else _ruin(one, many, ids)
	var verbs: Array = one.keys().filter(func(k: Variant) -> bool: return k in ["put", "set", "drop", "move", "turn", "rename"])
	if verbs.size() != 1:
		return "It needs exactly one of \"put\", \"set\", \"drop\", \"move\", \"turn\", \"rename\", \"script\", \"build\", \"ruin\" and \"clear\"."
	var verb: String = verbs[0]
	var extra: Array = {"put": ["as"], "set": ["to"], "drop": [], "move": ["by", "to"], "turn": ["degrees"], "rename": ["name"]}[verb]
	for key in one:
		if key != verb and not key in extra and key != "note":
			return "\"%s\" isn't known beside \"%s\". %s" % [str(key).left(40), verb, "It takes " + " or ".join(extra.map(func(e: String) -> String: return "\"%s\"" % e)) + "." if not extra.is_empty() else "It takes nothing else."]
	if verb in ["put", "set"]:
		if not one[verb] is String:
			return "\"%s\" takes one id, such as \"groups.guard\"." % verb
		return _put(one[verb], one, verb, ids)
	var some: Array = one[verb] if one[verb] is Array else [one[verb]]
	if some.is_empty() or some.size() > 500:
		return "\"%s\" takes one id or a list of them." % verb
	for id in some:
		if not id is String or _way(id).is_empty() or _value(id) == null:
			return "There is nothing called \"%s\".%s" % [str(id).left(80), _near_id(str(id))]
		if _table(_value(id)).get("locked") == true:
			return "\"%s\" is locked by your person. Ask them to unlock it." % id
	if verb == "rename":
		if some.size() != 1 or not one.get("name") is String:
			return "\"rename\" takes one id, and \"name\" is the new name without the part before the dot."
		var others: Array = edits.used_by(some[0]).map(func(m: Dictionary) -> String: return m.id)
		var to: String = edits.rename(some[0], one.name)
		if to != "":
			ids.append_array([some[0], to])
			for id in others:
				if not id in ids:
					ids.append(id)
		return "" if to != "" else edits.why
	if verb == "drop":
		for id in some:
			if SMALL.has(id):
				return "Every mission needs a \"%s\"." % id
			_own(id)
			if not (edits.remove([id]) if _way(id).size() > 1 and _way(id)[0] != "lists" else edits.set_part(_way(id), null)):
				return edits.why
			ids.append(id)
		return ""
	for id in some:
		if not _on_map(id):
			return "\"%s\" has no spot of its own. A group stands at its place, so move that, or give the group another \"at\"." % id
		_own(id)
	var box := Rect2()
	for id in some:
		var b: Rect2 = map_data.bounds_of(desk.layer_of(id), edits.entry(id))
		box = b if id == some[0] else box.merge(b)
	if verb == "turn":
		if not _is_number(one.get("degrees")):
			return "\"degrees\" is a number, clockwise."
		if not edits.turn(some, one.degrees, box.get_center()):
			return edits.why
	else:
		var by := Vector2.ZERO
		if map_data.is_point(one.get("by")):
			by = map_data.point(one.by)
		elif one.has("to"):
			var to = _spot(one.to)
			if not to is Vector2:
				return to
			by = to - box.get_center()
		else:
			return "Say how far, \"by\": [east, south] in metres, or where their middle goes, \"to\": [x, z]."
		if not edits.move(some, by):
			return edits.why
	ids.append_array(some)
	return ""


# Many at once, as the maker lays them with the mouse: houses, trees, cars or craters along a line or over an area.
func _build(one: Dictionary, ids: Array) -> String:
	if one.build is String and one.build == "hills":
		return _roll(one, ids)
	if one.build is String and map_data.kinds("props").has(one.build) and map_data.about("props", {"kind": one.build}).get("crosses", false):
		return _bridge(one, ids)
	for key in one:
		if not key in ["build", "along", "in", "gap", "sides", "roads", "yard", "note"]:
			return "\"%s\" isn't known beside \"build\". It takes \"along\" or \"in\", and \"gap\", \"sides\", \"roads\" and \"yard\"." % str(key).left(40)
	var houses: Array = map_data.kinds("buildings")
	var things: Array = map_data.kinds("props").filter(func(k: String) -> bool: return map_data.shape_of("props", {"kind": k}) == "spot")
	var kind := str(one.build)
	var layer := "buildings" if kind == "mixed" or kind in houses else "props" if kind in things else "craters" if kind == "crater" else ""
	if layer == "":
		return "\"build\" is one of: mixed (houses, farms and barns), %s, crater, hills, bridge, causeway. Anything else goes in with \"put\"." % ", ".join(houses + things)
	if desk.survey.is_empty():
		return "The editor doesn't know this map's own land yet, so nobody can say where there is room. Try again in a moment."
	if one.has("gap") and not one.gap in ["tight", "usual", "wide"]:
		return "\"gap\" is \"tight\", \"usual\" or \"wide\"."
	if one.has("sides") and not one.sides in (["both", "left", "right"] if layer == "buildings" else ["on", "both", "left", "right"]):
		return "\"sides\" is \"both\", \"left\" or \"right\", seen along the line, and for trees and things also \"on\"."
	if one.has("roads") and (not one.roads is bool or one.roads and layer != "buildings"):
		return "\"roads\" is true or false, and only goes with buildings."
	if one.has("yard") and (layer != "buildings" or not one.yard in map_data.w.fields.yard.choices):
		return "\"yard\" is one of: %s, and only goes with buildings." % ", ".join(map_data.w.fields.yard.choices.keys())
	if one.has("along") == one.has("in"):
		return "Say where: \"along\": [spot, spot, ...] or \"in\": [corner, corner], or a place."
	var most: int = int(map_data.limits.get(layer, 200)) - edits.ids(layer).size()
	var how := {"layer": layer, "kind": kind if kind != "mixed" and layer != "craters" else "house" if layer == "buildings" else "", "mixed": kind == "mixed",
		"gap": one.get("gap", "usual"), "sides": one.get("sides", "both" if layer == "buildings" else "on"), "road": one.get("roads") == true,
		"yard": one.get("yard", "none"), "yards": int(map_data.limits.get("yards", 0)) - desk.with_yards(), "seed": 1 + edits.ids(layer).size() * 7, "most": maxi(most, 0)}
	var street: RefCounted = desk.street
	street.check.check(edits.scenario, desk.survey)
	var made := []
	var roads := []
	if one.has("along"):
		if not one.along is Array or one.along.size() < 2 or one.along.size() > 100:
			return "\"along\" is a list of 2 to 100 spots."
		var line := PackedVector2Array()
		for at in one.along:
			var p = _spot(at)
			if not p is Vector2:
				return p
			line.append(p)
		made = street.along(line, how) if layer == "buildings" else street.row(line, how)
		roads = street.ways(line) if how.road else []
	else:
		var area = _area(one["in"])
		if not area is Rect2:
			return area
		made = street.inside(area, how) if layer == "buildings" else street.strewn(area, how)
		roads = street.ways_inside(area, how) if how.road else []
	if made.is_empty():
		return "There is no room for a single one there." if most > 0 else "There are as many already as a map can hold."
	if not roads.is_empty():
		roads = desk.led_on(roads, made)
		if not desk.own("country.roads"):
			return "The editor doesn't know the map's own roads yet. Try again in a moment, or leave \"roads\" out."
	for road in roads:
		ids.append(edits.add("country.roads", {"points": Array(road).map(func(p: Vector2) -> Array: return map_data.to_data(p))}))
	for entry in made:
		ids.append(edits.add(layer, entry))
	return edits.why if "" in ids else ""


# A bridge or causeway from bank to bank. From one spot on the water it goes the shortest way.
func _bridge(one: Dictionary, ids: Array) -> String:
	for key in one:
		if not key in ["build", "along", "look", "note"]:
			return "\"%s\" isn't known beside a bridge. It takes \"along\", and \"look\"." % str(key).left(40)
	if not one.get("along") is Array or one.along.is_empty() or one.along.size() > 2:
		return "\"along\" is one spot on the water, or one on each bank."
	if desk.survey.is_empty():
		return "The editor doesn't know this map's own land yet, so nobody can say where the banks are. Try again in a moment."
	var line := PackedVector2Array()
	for at in one.along:
		var p = _spot(at)
		if not p is Vector2:
			return p
		line.append(p)
	line = desk.over_water(line, true)
	if line.size() != 2:
		return "There is no water at this spot."
	var entry := {"kind": one.build, "points": Array(line).map(func(p: Vector2) -> Array: return map_data.to_data(p))}
	if one.has("look"):
		entry["look"] = one.look
	ids.append(edits.add("props", entry))
	return edits.why if "" in ids else ""


# Hills with dice, where houses, roads and water leave room.
func _roll(one: Dictionary, ids: Array) -> String:
	var how := {"seed": 1 + edits.ids("country.hills").size() * 7}
	for key in one:
		if not key in ["build", "in", "amount", "width", "height", "note"]:
			return "\"%s\" isn't known beside \"build\": \"hills\". It takes \"in\", \"amount\", \"width\" and \"height\"." % str(key).left(40)
	if one.has("amount") and not (one.amount is String and one.amount in desk.rolling.AMOUNT):
		return "\"amount\" is \"few\", \"some\" or \"many\"."
	how["amount"] = one.get("amount", "some")
	for key in ["width", "height"]:
		if one.has(key):
			if not _is_number(one[key]):
				return "\"%s\" is a number of metres." % key
			how[key] = one[key]
	if one.has("in"):
		var area = _area(one["in"])
		if not area is Rect2:
			return area
		how["inside"] = area
	if desk.survey.is_empty():
		return "The editor doesn't know this map's own land yet, so nobody can say where there is room. Try again in a moment."
	how["most"] = int(map_data.limits.get("hills", 60)) - edits.ids("country.hills").size()
	if how.most < 1:
		return "There are as many already as a map can hold."
	var made: Array = desk.rolling.roll(edits.scenario.get("map", {}), desk.survey, how)
	if made.is_empty():
		return "There is no room for a single one there. Houses, roads, water and starting places need flat land around them."
	for hill in made:
		ids.append(edits.add("country.hills", hill))
	return edits.why if "" in ids else ""


# Houses in ruins or gone, also those that the map has by itself.
func _ruin(one: Dictionary, verb: String, ids: Array) -> String:
	for key in one:
		if not key in [verb, "share", "note"]:
			return "\"%s\" isn't known beside \"%s\". It takes \"share\"." % [str(key).left(40), verb]
	var area = _area(one[verb])
	if not area is Rect2:
		return area
	var share := _number(one.get("share"), 100.0)
	if one.has("share") and (not _is_number(one.share) or share < 1.0 or share > 100.0):
		return "\"share\" is how many of them in a hundred, 1 to 100."
	if desk.survey.is_empty():
		return "The editor doesn't know this map's own houses yet. Try again in a moment."
	var some: Array = desk.houses_in(area, share * 0.01)
	if some.is_empty():
		return "No whole house stands there that could still be changed."
	var changes: Array = some.filter(desk.houses.is_one)
	if edits.ids("changes").size() + changes.size() > int(map_data.limits.get("changes", 100)):
		return "That would be more changed houses than a map can hold. Take a smaller area or share."
	ids.append_array(desk.change_these(some, verb == "clear"))
	return ""


# [corner, corner], or a place: a rectangle, or why it isn't one.
func _area(what: Variant) -> Variant:
	if what is String:
		var there := spots_of([what]) if not _way(what).is_empty() else Rect2()
		return there if there.has_area() else _spot(what) if not _spot(what) is Vector2 else "\"%s\" has no size." % what.left(60)
	if not what is Array or what.size() != 2:
		return "An area is [corner, corner], such as [[-60, 20], [40, 90]], or a place such as \"places.mill\"."
	var a = _spot(what[0])
	var b = _spot(what[1])
	if not a is Vector2 or not b is Vector2:
		return a if not a is Vector2 else b
	var out := Rect2(a, Vector2.ZERO).expand(b)
	return out if out.has_area() else "This area is empty."


func _put(id: String, one: Dictionary, verb: String, ids: Array) -> String:
	var way := _way(id)
	if way.is_empty():
		return _why_no_id(id)
	var key := "as" if verb == "put" else "to"
	if not one.has(key):
		return "\"%s\" needs \"%s\"." % [verb, key]
	var value = one[key]
	var single: bool = way.size() == 1
	if way[0] == "lists" and not single:
		return _put_list(id, value, verb, ids)
	if not single and not value is Dictionary:
		return "\"%s\" for \"%s\" is an entry in { }." % [key, id]
	if single and verb == "set":
		return "\"%s\" is one value. Use \"put\"." % id
	if _table(_value(id)).get("locked") == true:
		return "\"%s\" is locked by your person. Ask them to unlock it." % id
	var now = _value(id)
	if verb == "set" and now == null:
		return "There is nothing called \"%s\" yet. Use \"put\" to make it.%s" % [id, _near_id(id)]
	if not single and not _is_name(way[-1]):
		return "\"%s\" isn't a name. Names are small letters, digits and _, and begin with a letter." % str(way[-1]).left(60)
	ids.append(id)
	if single:
		return "" if edits.set_part(way, value) else edits.why
	_own(id)
	if now == null:
		return "" if edits.add(map_data.split(id)[0], value, way[-1]) != "" else edits.why
	var fields: Dictionary = value.duplicate(true)
	if verb == "put":
		for f in now:
			if not fields.has(f):
				fields[f] = null
	else:
		# "do.1.place" is a spot inside the entry.
		for f in value:
			if str(f).contains("."):
				fields.erase(f)
				if not (edits.take_out(id, f) if value[f] == null else edits.put_in(id, f, value[f])):
					return "%s has no spot \"%s\". A list counts from 0." % [id, str(f).left(60)]
	return "" if fields.is_empty() or edits.change(id, fields) else edits.why


## A list of groups holds only names, so it is always written whole.
func _put_list(id: String, value: Variant, verb: String, ids: Array) -> String:
	var way := _way(id)
	if verb == "set" or not value is Array:
		return "\"%s\" is a list of groups. Write all of it: {\"put\": \"%s\", \"as\": [\"truck_1\", \"truck_2\"]}." % [id, id]
	if not _is_name(way[1]):
		return "\"%s\" isn't a name. Names are small letters, digits and _, and begin with a letter." % way[1].left(60)
	ids.append(id)
	if not edits.scenario.get("lists") is Dictionary:
		return "" if edits.set_part(["lists"], {way[1]: value}) else edits.why
	return "" if edits.set_part(way, value) else edits.why


func _own(id: String) -> void:
	if _on_map(id) and desk.is_land(desk.layer_of(id)):
		desk.own(desk.layer_of(id))


func _take_back(with: Dictionary) -> Dictionary:
	var there := made.filter(func(m: Dictionary) -> bool: return edits.has_step(m.step))
	if there.is_empty():
		return _no("None of your changes is there to be taken back.")
	var one: Dictionary = there[-1]
	if with.has("step"):
		var wanted := there.filter(func(m: Dictionary) -> bool: return _is_number(with.step) and m.step == int(with.step))
		if wanted.is_empty():
			return _no("Step %s isn't one of yours that is still there. Yours are: %s." % [str(with.step).left(20), "; ".join(there.slice(-12).map(func(m: Dictionary) -> String: return "%d %s" % [m.step, m.what]))])
		one = wanted[0]
	for id in one.ids:
		if unfinished.has(id):
			return _no("Nothing was taken back. Your person is writing the script of %s just now. Ask them to finish it first." % id)
	return take_back(one)


## Also for the button beside a change in the window. Then the assistant hears of it the next time it looks.
func take_back(one: Dictionary, by_person := false) -> Dictionary:
	if by_person and edits.has_step(one.step):
		_taken.append("Your person took back your step %d: %s" % [one.step, one.what])
	changing = true
	var kept := []
	var good := true
	var held: Dictionary = window.desk.held_steps()
	if edits.last_step() == one.step:
		edits.undo()
	else:
		var back: Dictionary = edits.take_back(one.step)
		kept = back.get("kept", [])
		good = not back.get("ids", []).is_empty()
	window.desk.follow_steps(held)
	changing = false
	_checked = {}
	if not good:
		return _no(edits.why)
	one["told_gone"] = true
	one["gone"] = true
	made.erase(one)
	for id in one.ids:
		marks.erase(id)
		gone.erase(id)
	var text := "Taken back: %s." % one.what
	if not kept.is_empty():
		text += " These were changed again since, so they stayed: %s." % ", ".join(kept)
	var errors := _found().filter(func(f: Dictionary) -> bool: return f.level == "error")
	if not errors.is_empty():
		text += "\nWhat is wrong now:\n" + "\n".join(errors.slice(0, 20).map(func(f: Dictionary) -> String: return "- " + _finding(f)))
	return _yes(text)


## Everything that was done for one wish, as one step.
func take_all_back(request: int) -> Dictionary:
	var all := made.filter(func(m: Dictionary) -> bool: return m.request == request and edits.has_step(m.step))
	if all.size() == 1:
		return take_back(all[0], true)
	changing = true
	var held: Dictionary = window.desk.held_steps()
	var back: Dictionary = edits.take_all_back(all.map(func(m: Dictionary) -> int: return m.step))
	window.desk.follow_steps(held)
	changing = false
	_checked = {}
	if back.get("ids", []).is_empty():
		return _no(edits.why)
	for one in all:
		_taken.append("Your person took back your step %d: %s" % [one.step, one.what])
		one["told_gone"] = true
		one["gone"] = true
		made.erase(one)
	keep_all()
	var kept: Array = back.kept
	return _yes("Taken back: %d changes." % all.size() + (" These were changed again since, so they stayed: %s." % ", ".join(kept) if not kept.is_empty() else ""))


# --- Trying and showing

func _try(with: Dictionary) -> Dictionary:
	var pack: Dictionary = window.files.check_all(edits.scenario)
	var errors: Array = pack.found.filter(func(f: Dictionary) -> bool: return f.level == "error")
	if not errors.is_empty():
		return _no("It can't be tried before these errors are mended:\n" + "\n".join(errors.slice(0, 25).map(func(f: Dictionary) -> String: return "- " + _finding(f))))
	var plan := with.duplicate(true)
	var by_itself: bool = plan.get("through") is bool and plan.through
	plan.erase("through")
	plan["scenario"] = window.files.check_name()
	var script: GDScript = load_part.call("story/dry_run.gd")
	var wrong: Array = script.mistakes(plan, pack.reader.scenarios, window.files.people())
	if _number(plan.get("minutes"), 30.0) > 90.0:
		wrong.append("\"minutes\" is at most 90 here.")
	if not wrong.is_empty():
		return _no("The dry run can't be played:\n- " + "\n- ".join(wrong))
	if not plan.has("minutes"):
		plan["minutes"] = minf(90.0, _number(edits.scenario.get("minutes"), 15.0) * 2.0)
	var report := _played(script, pack, plan, by_itself)
	var out := ["%s after %d:%02d." % ["Ended with \"%s\"" % report.ending if report.ended else "NO END: it still ran", int(report.seconds) / 60, int(report.seconds) % 60]]
	for text in report.wrong:
		out.append("Not as expected: " + text)
	for line in report.get("told", []):
		out.append("%d:%02d  %s" % [int(line.t) / 60, int(line.t) % 60, line.text])
	var never: Array = report.get("never_ran", [])
	if not never.is_empty():
		out.append("Never ran: " + ", ".join(never))
	if by_itself and not plan.then.is_empty():
		out.append("What was done for it, as a `then` of your own: " + JSON.stringify(plan.then))
	out.append("Nobody fights in a dry run. It shows whether the story holds together, not whether the fight is fair.")
	return _yes(_lines(out, MOST_LINES))


# With `by_itself` the players' part is played, too, and what it does is added to the plan.
func _played(script: GDScript, pack: Dictionary, plan: Dictionary, by_itself: bool) -> Dictionary:
	var run: RefCounted = script.new()
	run.know_limits(load_part.call("story/from_above.gd"), load_part.call("gods_eye/limits.gd"))
	var player: RefCounted = null
	if by_itself:
		plan.merge({"then": [], "answers": {}})
		load_part.call("story/play_through.gd").answer_all(edits.scenario, plan)
		player = load_part.call("story/play_through.gd").new()
	run.begin(load_part.call("story/engine.gd").new(), pack.reader.for_play(plan.scenario, "", script.before(plan)), plan, words_list, pack.reader.words)
	if player != null:
		player.setup(run)
	while run.is_running():
		run.step()
		if player != null:
			player.go_on(plan)
	return run.finish()


func _show(with: Dictionary) -> Dictionary:
	if with.has("at"):
		var at = _spot(with.at)
		if not at is Vector2:
			return _no(at)
		window.go_to(at)
		return _yes("Your person's window shows %s now." % _make_ground().spot(at))
	var ids = with.get("ids")
	if ids is String:
		ids = [ids]
	var there: Array = _list(ids).filter(func(id: Variant) -> bool: return id is String and not _way(id).is_empty() and _value(id) != null)
	if there.is_empty():
		return _no("Say what to show: {\"ids\": [\"places.mill\"]} or {\"at\": [120, -340]}.")
	var spots := spots_of(there)
	if not spots.has_area():
		return _no("None of these has a spot on the map.")
	desk.choose(there.filter(_on_map))
	window.go_to_area(spots)
	return _yes("Your person's window shows it now.")


func _is_outside(id: String) -> bool:
	var half: float = map_data.half_of(_table(edits.scenario.get("map")), desk.survey)
	var e = _value(id) if _on_map(id) else null
	if half <= 0.0 or not e is Dictionary or map_data.points_of(desk.layer_of(id), e).is_empty():
		return false
	return not Rect2(-half, -half, half * 2.0, half * 2.0).has_point(map_data.bounds_of(desk.layer_of(id), e).get_center())


## Where these things lie, for the view. Things without a spot are left out.
func spots_of(ids: Array) -> Rect2:
	var out := Rect2()
	var any := false
	for id in ids:
		var at: String = id
		if id.begins_with("groups.") and not _on_map(id):
			at = "places." + str(_table(_value(id)).get("at", ""))
		var e = _value(at) if _on_map(at) else null
		if e is Dictionary and not map_data.points_of(desk.layer_of(at), e).is_empty():
			var box: Rect2 = map_data.bounds_of(desk.layer_of(at), e).grow(10.0)
			out = out.merge(box) if any else box
			any = true
	return out


# --- Words and the guide

func _words(with: Dictionary) -> Dictionary:
	var about := str(with.get("about", "")).strip_edges().to_lower()
	var chapters := _chapters()
	if about == "":
		return _yes("Ask for one of these. Lists of words: %s. Chapters of the guide: %s. Or a single word, such as \"enters\"." % [", ".join(_word_lists()), "; ".join(chapters.keys())])
	if about in _word_lists():
		var out := []
		for n in words_list[about]:
			out.append(_word_text(about, n))
		return _yes("\n".join(out))
	for n in chapters:
		if n.to_lower() == about:
			return _yes(chapters[n])
	var out := []
	for list in _word_lists():
		if words_list[list].has(about):
			out.append(_word_text(list, about))
	for n in chapters:
		if out.is_empty() and n.to_lower().contains(about):
			return _yes(chapters[n])
	if out.is_empty():
		return _no("Nothing is known about \"%s\". There are the lists %s, and these chapters: %s." % [about.left(60), ", ".join(_word_lists()), "; ".join(chapters.keys())])
	return _yes("\n".join(out))


func _word_lists() -> Array:
	return words_list.keys().filter(func(k: String) -> bool: return words_list[k] is Dictionary and k != "map" and k != "limits")


func _word_text(list: String, n: String) -> String:
	var e = words_list[list][n]
	if e is Dictionary and e.get("soon") == true:
		return "%s \"%s\": not built yet, so a mission can't use it." % [list.trim_suffix("s"), n]
	return "%s \"%s\": %s" % [list.trim_suffix("s"), n, _json(e) if e is Dictionary else str(e)]


func _chapters() -> Dictionary:
	var out := {}
	for part in ("\n" + guide).split("\n## ").slice(1):
		out[part.get_slice("\n", 0).strip_edges()] = "## " + part
	return out


# --- What is wrong

func _found() -> Array:
	if not _checked.has("found"):
		var found: Array = window.files.check_all(edits.scenario).found
		var known := {}
		for f in found:
			known[f.text] = true
		# With the land of the map, more can be said.
		for f in window.checker.check(edits.scenario, desk.survey, desk.code_land):
			if not known.has(f.text):
				found.append(f)
		var order := {"error": 0, "warning": 1, "note": 2}
		var sorted := []
		for level in order:
			sorted.append_array(found.filter(func(f: Dictionary) -> bool: return f.level == level))
		_checked["found"] = sorted
	return _checked.found


func _finding(f: Dictionary) -> String:
	var where := str(f.get("where", ""))
	if where == "":
		where = str(f.get("id", ""))
	return "%s: %s%s%s" % [f.level, where + ": " if where != "" else "", f.text, " Did you mean \"%s\"?" % f.near if f.has("near") else ""]


# --- Ids and spots

## "groups.guard" -> ["groups", "guard"], "title" -> ["title"]. [] if a mission has no such part.
func _way(id: String) -> Array:
	if id.length() > 120:
		return []
	var on_map: Array = map_data.split(id)
	if not on_map.is_empty():
		return map_data.path_of(on_map[0]) + [on_map[1]]
	if id in _single:
		return [id]
	var dot := id.find(".")
	var part := id.left(dot) if dot > 0 else ""
	return [part, id.substr(dot + 1)] if (_parts.has(part) or part == "lists") and id.length() > dot + 1 else []


func _on_map(id: String) -> bool:
	var parts: Array = map_data.split(id)
	return not parts.is_empty() and (parts[0] == "places" or not parts[0] in map_data.SCENARIO_LAYERS \
		or parts[0] == "groups" and map_data.is_point(_table(edits.entry(id)).get("at")))


func _value(id: String) -> Variant:
	if _on_map(id):
		return desk.entry(id)
	var here = edits.scenario
	for step in _way(id):
		here = here.get(step) if here is Dictionary else null
	return here


func _all_parts() -> Array:
	return _parts.keys() + map_data.layers() + _single


func _why_no_id(id: String) -> String:
	if _parts.has(id) or id in map_data.layers():
		return "\"%s\" is a whole part. Name one entry in it, such as \"%s.some_name\"." % [id, id]
	if id == "map" or id.begins_with("map."):
		return "Things on the map are named without \"map\", such as \"works.north_trench\". Only your person chooses the map."
	return "A mission has no part for \"%s\".%s The parts are %s." % [id.left(80), _near_id(id), ", ".join(_all_parts())]


func _near_id(id: String) -> String:
	var best := ""
	var least := 0.6
	var all := _all_parts() if not id.contains(".") else []
	for part in _parts:
		for n in _table(edits.scenario.get(part)):
			all.append("%s.%s" % [part, n])
	for one in all.slice(0, 2000):
		var alike: float = one.similarity(id)
		if alike > least:
			least = alike
			best = one
	return " Did you mean \"%s\"?" % best if best != "" and best != id else ""


## A Vector2, or in words why it isn't one: [x, z], a pin such as "A", or something with a spot such as "places.mill".
func _spot(at: Variant) -> Variant:
	if map_data.is_point(at):
		return map_data.point(at)
	if at is String:
		for pin in pins:
			if pin.name == at.to_upper().trim_prefix("PIN "):
				return pin.at
		var box := spots_of([at]) if not _way(at).is_empty() else Rect2()
		if box.has_area():
			return map_data.middle_of(desk.layer_of(at), _value(at)) if _on_map(at) else box.get_center()
	return "\"%s\" isn't a spot. Give [x, z] in metres, the letter of a pin, or something that lies on the map, such as \"places.mill\"." % str(at).left(60)


func _make_ground() -> RefCounted:
	var g: RefCounted = load_part.call("edit/ground.gd").new()
	g.setup(map_data, edits.scenario, desk.survey, window.files.words)
	return g


# --- Small things

func _yes(text: String) -> Dictionary:
	return {"ok": true, "text": text.left(MOST_LETTERS)}


func _no(text: String) -> Dictionary:
	return {"ok": false, "text": text.left(MOST_LETTERS)}


static func _lines(all: Array, most: int) -> String:
	return "\n".join(all.slice(0, most)) + ("\n... and %d more lines" % (all.size() - most) if all.size() > most else "")


static func _ago(seconds: float) -> String:
	return "%d seconds" % roundi(seconds) if seconds < 90.0 else "%d minutes" % roundi(seconds / 60.0)


func _said(text: Variant) -> String:
	return _short(window.files.words(text) if text is String else text, 120).trim_prefix("\"").trim_suffix("\"")


# Whole numbers without ".0", as in the file.
func _json(value: Variant) -> String:
	return JSON.stringify(_neat(value), "", false)


static func _neat(value: Variant) -> Variant:
	if value is Dictionary:
		var out := {}
		for k in value:
			out[k] = _neat(value[k])
		return out
	if value is Array:
		return value.map(_neat)
	return int(value) if value is float and value == floorf(value) and absf(value) < 1e15 else value


func _short(value: Variant, most: int) -> String:
	var text := _json(value)
	return text if text.length() <= most else text.left(most) + "..."


static func _pair(p: Vector2) -> String:
	return "[%d, %d]" % [roundi(p.x), roundi(p.y)]


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _list(value: Variant) -> Array:
	return value if value is Array else []


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


static func _number(value: Variant, otherwise: float) -> float:
	return float(value) if _is_number(value) else otherwise


static func _is_name(text: String) -> bool:
	return RegEx.create_from_string("^[a-z][a-z0-9_]{0,47}\\z").search(text) != null
