extends RefCounted
## The saved dry runs of the open mission. Each says what the maker let happen and how it went then. After a change they are
## played again behind the window, a little in every picture, and what no longer comes out the same turns up among the problems.
## They lie in the pack's folder dry/, the same files that box.gd plays.

var budget := 4               # thousandths of a second in a picture
const MOST_MINUTES := 90.0

var window: CanvasLayer
var files: RefCounted:
	get: return window.files

## {name: plan}, as they fit the mission now: with a new name for a group they follow at once, and the files on saving.
var plans := {}
## {name: [what is wrong, ...]}. Without an entry it hasn't been played since the last change.
var results := {}

var _written := {}           # {name: text}, as the files are
var _waiting := []
var _beside := {}            # the mission being made ready on another core, see to_play_beside in files.gd
var _given_up := []          # the same, for a mission that has changed since. Each is kept until its core is through
var _reader: RefCounted
var _run: RefCounted
var _now := ""
var _roads: RefCounted       # by_road.gd, with the land of `_land`
var _land := 0
var _untold := false         # were some played since `go_on` last said that all are done?


## Another mission is open.
func begin() -> void:
	stop()
	results = {}
	plans = files.dry_runs()
	_written = {}
	for n in plans if files.is_mine() else {}:
		_written[n] = _text(plans[n])


func stop() -> void:
	if _run != null:
		_run.finish()
	if not _beside.is_empty():
		_beside.reader.stopped = true
		_given_up.append(_beside)
		_beside = {}
	_given_up = _given_up.filter(func(one: Dictionary) -> bool: return files.ready_to_play(one) == null)
	_run = null
	_reader = null
	_waiting = []
	_untold = false


## The mission changed. They are played again once it has no mistakes.
func start_again() -> void:
	stop()
	results = {}
	if plans.is_empty():
		return
	_beside = files.to_play_beside(window.desk.edits.scenario)


func is_busy() -> bool:
	return is_getting_ready() or _run != null or not _waiting.is_empty()


func is_getting_ready() -> bool:
	return not _beside.is_empty()


## True once, when the last of them has been played. That can be found out a picture later: the time for one may be over
## just as the last run ends.
func go_on() -> bool:
	if is_getting_ready():
		var made: Variant = files.ready_to_play(_beside)
		if made == null:
			return false
		_beside = {}
		if made.wrong.is_empty():
			_reader = made.reader
			_waiting = plans.keys()
			_untold = true
	var until := Time.get_ticks_usec() + budget * 1000
	while is_busy():
		_a_little(until if budget > 0 else 0)
		if Time.get_ticks_usec() >= until:
			break
	if is_busy() or not _untold:
		return false
	_untold = false
	_reader = null
	return true


# Not longer than `until`, if that isn't 0. In a large mission each step takes a thousandth of a second, and 20 of them in every picture
# made the editor stutter for seconds after each change.
func _a_little(until: int) -> void:
	if _run == null:
		_now = _waiting.pop_front()
		var wrong := mistakes(plans[_now], _reader)
		if not wrong.is_empty():
			results[_now] = wrong
			return
		_run = begin_run(_reader, plans[_now])
	for i in 20:
		if not _run.is_running():
			results[_now] = _run.finish().wrong
			_run = null
			return
		_run.step()
		if until > 0 and Time.get_ticks_usec() >= until:
			return


func mistakes(plan: Dictionary, reader: RefCounted) -> Array:
	plan["scenario"] = files.check_name()
	return window.late.call("story/dry_run.gd").mistakes(plan, reader.scenarios, files.people())


## `plan` has gone through `mistakes`. However long it says, it ends after MOST_MINUTES.
func begin_run(reader: RefCounted, plan: Dictionary) -> RefCounted:
	var run = window.late.call("story/dry_run.gd").new()
	run.know_limits(window.late.call("story/from_above.gd"), window.late.call("gods_eye/limits.gd"))
	var played: Dictionary = reader.scenarios[files.check_name()]
	# Older ones were kept with everybody walking straight ahead, and come out as they were.
	if plan.get("travel") == "distance":
		run.find_way = _way_on(played.map if played.get("map") is Dictionary else {})
	var usual: Variant = played.get("minutes", 30)
	plan = plan.merged({"minutes": minf(MOST_MINUTES, float(plan.get("minutes", usual * 2)))}, true)
	run.begin(window.scripts["story/engine.gd"].new(), reader.for_play(files.check_name(), "", run.before(plan)), plan, files.words_list, reader.words)
	return run


# Reading the land takes a moment, and a run begins with every click.
func _way_on(map: Dictionary) -> Callable:
	var survey: Dictionary = window.desk.survey
	var land := [map, survey].hash()
	if _roads == null or _land != land:
		_land = land
		_roads = window.scripts["edit/by_road.gd"].new()
		_roads.map_data = window.desk.map_data
		_roads.read(map, survey)
	return _roads.around


## The first thing that came out differently. What a trigger still waits for is told in words by the dry run itself.
func in_words(wrong: Array) -> String:
	var lost := _lost_in(str(wrong[0]))
	if lost != null:
		return window.look.say("map.dry.test_lost", {"kind": window.advice.KINDS.get(lost.get_string(1), lost.get_string(1)), "name": window.mission.readable(lost.get_string(2))})
	return window.named(str(wrong[0]).get_slice(" Missing: ", 0))


# What a test names and the mission doesn't have any more.
func _lost_in(sentence: String) -> RegExMatch:
	return RegEx.create_from_string("^(?:then\\[\\d+\\]|expect|gone): [Tt]here is no (.+?) called \"(.*?)\"").search(sentence)


## The plan of a test without what isn't in the mission any more. Empty if nothing of that kind is wrong with it.
func without_lost(called: String) -> Dictionary:
	var plan: Dictionary = plans.get(called, {}).duplicate(true)
	var places := []
	var names := []
	for sentence in results.get(called, []):
		var lost := _lost_in(str(sentence))
		if lost == null:
			continue
		if sentence.begins_with("then["):
			places.append(int(sentence.get_slice("[", 1)))
		else:
			names.append([sentence.get_slice(":", 0), lost.get_string(2)])
	if places.is_empty() and names.is_empty():
		return {}
	if plan.get("then") is Array:
		plan.then = range(plan.then.size()).filter(func(i: int) -> bool: return not i in places).map(func(i: int): return plan.then[i])
	for one in names:
		if one[0] == "gone":
			plan.gone.erase(one[1])
			continue
		for key in ["ran", "never", "done", "failed"]:
			if plan.expect.get(key) is Array:
				plan.expect[key].erase(one[1])
	return plan


## For the list of problems.
func problems() -> Array:
	var out := []
	for n in results:
		if not results[n].is_empty():
			out.append({"level": "warning", "text": in_words(results[n]), "test": n})
	return out


## All missions of a pack have theirs in one folder, so another one's name isn't free either.
func is_free(called: String) -> bool:
	return called != "" and not plans.has(called) and not files.has_dry_run(called)


## Keeps a plan as a test. It goes into the file at once if the mission has one, and otherwise when that is saved.
func keep(called: String, plan: Dictionary) -> void:
	plans[called] = plan.duplicate(true)
	results[called] = []
	if files.save_dry_run(called, plans[called]):
		_written[called] = _text(plans[called])
	else:
		window.not_kept_yet()


## Those that lie in no file as they are now, for the safety copy.
func unsaved() -> Dictionary:
	var out := {}
	for n in plans:
		if _is_late(n):
			out[n] = plans[n]
	return out


# Also after the pack was taken away and a new one was made, which has none of them yet.
func _is_late(called: String) -> bool:
	return _written.get(called) != _text(plans[called]) or not files.has_dry_run(called)


## From a safety copy, after `begin`. One of a mission without a file has all of them, also in what isn't there any more.
func take(some: Dictionary) -> void:
	if files.folder == "":
		plans = {}
	plans.merge(some, true)
	start_again()


func drop(called: String) -> void:
	plans.erase(called)
	results.erase(called)
	_waiting.erase(called)
	if _now == called and _run != null:
		_run.finish()
		_run = null
	if _written.has(called):
		files.drop_dry_run(called)
		_written.erase(called)


func renamed(part: String, from: String, to: String) -> void:
	for n in plans:
		plans[n] = window.desk.edits.mentions.renamed_in_dry_run(plans[n], part, from, to)


## The mission was written, so what changed in the tests is as well.
func save() -> void:
	for n in plans:
		if _is_late(n) and files.save_dry_run(n, plans[n]):
			_written[n] = _text(plans[n])


static func _text(plan: Dictionary) -> String:
	return JSON.stringify(plan, "", true)


# A thread may not outlive what it works on.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for one in _given_up + ([_beside] if not _beside.is_empty() else []):
			if one.thread != null:
				one.reader.stopped = true
				one.thread.wait_to_finish()
