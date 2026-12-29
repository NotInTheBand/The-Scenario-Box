extends Control
## The dry run: the mission's triggers play on the map, and the maker says who falls, who is noticed and what players answer.
## Nobody fights. This is the part under the map, with the buttons and the line of time. `side` is what stands on the right.
##
## Whatever the maker lets happen goes into `plan`, the same plan that dry/<name>.json holds. So every way back is the same:
## the run begins anew and is played up to that time, and it comes out the same each time.

const BUDGET := 12           # thousandths of a second in a picture
const HIGH := 236.0
const TIME := 92.0
const LOWER := 10.0          # so much less is the line of time where there is little room
const MAP_LEAST := 210.0
const SPEEDS := [1, 4, 16]
const NAMES_GROUPS := ["kill", "put", "walk", "to", "capture", "notice", "what", "shoot_at", "run_low", "group"]
const REACTS := 1.5          # seconds until a trigger has surely heard of something
const TRACK_EVERY := 0.5     # seconds between two points of the way that is drawn
const MOST_ROWS := 120
const MOST_WAITING := 8
const FAR_ENOUGH := 60.0          # metres from where a silence began, so that an area there isn't entered at once

## Up to here a run in which nobody does anything waits for a countdown, in seconds of battle.
const LONGEST_IDLE := 3600.0
var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var mission: RefCounted:
	get: return window.mission

var side: Control
var on := false
var plan := {}
var run: RefCounted
var playing := false
var speed := 4
## The saved test that is being looked at.
var test := ""

const LOW := 230.0

var _reader: RefCounted
var _owed := 0.0
var _goal := -1.0            # it is played up to this time as fast as it goes
var _next_from := -1         # until something is seen that comes after this one
var _ended := false
var _by_itself: RefCounted     # while it plays the players' part, too
var _outcome := ""
var _won_after := {}           # side -> when it has won, played through
var _of_through := []         # what "Play it through" let happen: a new press doesn't build upon it
var _before_through := {}      # the plan as the maker had it, for the turn of the other side
var _shows := []               # what the run shows about the mission: {text, colour, weight, id, at}
var _idle: RefCounted           # a second run in which the players do nothing
var _idle_plan := {}
var _is_won := false              # whether the side for which it was played has won
var _warns := false            # whether the outcome says something that has to be mended
var _late := false           # the mission has changed since
var _tracks := {}
var _times := {}                 # when each group was at the points of its track
var _tracked := 0.0
var _rows := []              # {t, title, id, you, lines}
var _boxes := []             # those of them that are on the screen: {row, lines (how many), last, box}
var _read_to := 0
var _question := {}
var _last_from_above := {}      # the line of the plan about which the next answer is
var _asked_again := ""             # the talk whose question is to stop the clock, although it is on its way to a time
var _choices := []           # of the question asked last
var _left_open := {}         # talks that nobody shall answer
var _fell := {}              # group -> how many were lost, for the names on the map
var _waiting_known := -9.0
var _asked := []             # [left end of a label, ...] while the line is drawn

var _sound: Node              # plays what is heard, at the usual speed
var _start: Button
var _play: Button
var _next: Button
var _speed: Control
var _clock: Label
var _let: Array[Button] = []
var _time: Control
var _foot: HFlowContainer
var _button_rows := []              # the three rows of buttons, which can each take more than one line
var _still_head: Label
var _below: ScrollContainer
var _note: Label
var _happened: VBoxContainer
var _scroll: ScrollContainer
var _ask_box: VBoxContainer
var _call_box: VBoxContainer
var _above_box: VBoxContainer
var above: RefCounted        # dry_above.gd: what somebody above can do, in a scenario with limits
var _calls := []             # those with a button now
var _still: VBoxContainer
var _drag := false
var _moved := 0.0
var _held := ""             # the group that is being pulled somewhere
var _to := Vector2.ZERO
var _pressed_at := Vector2.ZERO


func _say(key: String, values := {}) -> String:
	return look.say("map.dry." + key, values)


func setup() -> void:
	custom_minimum_size.y = HIGH
	var back: PanelContainer = parts.sheet("top")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var all: VBoxContainer = look.column(4)
	all.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var inside: Control = parts.scroll(parts.padded(all, 14, 10, 14, 8))
	inside.get_child(0).size_flags_vertical = Control.SIZE_EXPAND_FILL
	back.add_child(inside)
	# In a narrow window each of the rows goes on in a next line.
	var row: HFlowContainer = look.flow(8)
	all.add_child(row)
	_button_rows.append(row)
	_start = parts.button(_say("start"), to_start, "", _say("start_tip"))
	_play = parts.button(_say("play"), func() -> void: play(not playing), "", _say("play_tip"))
	_play.custom_minimum_size.x = 72
	_next = parts.button(_say("next"), next, "", _say("next_tip"))
	# The one that shows the most with one press stands out.
	var through: Button = parts.main_button(_say("through"), play_through)
	through.tooltip_text = _say("through_tip")
	for b in [through, _start, _play, _next]:
		row.add_child(b)
	_speed = parts.choice(SPEEDS.map(func(n: int) -> Array: return [n, "%d×" % n if n > 1 else _say("heard")]), speed, func(n: int) -> void: speed = n, true)
	_speed.get_child(0).tooltip_text = _say("heard_tip")
	row.add_child(_speed)
	_clock = look.label("0:00", 20, look.INK, 640)
	_clock.custom_minimum_size.x = 76
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_clock)
	row = look.flow(8)
	all.add_child(row)
	_button_rows.append(row)
	var label: Label = look.label(_say("let"), 14, look.SOFT)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	for one in ["notice", "lose", "person", "more"]:
		var b: Button = parts.button(_say("let_" + one), Callable())
		b.pressed.connect(func() -> void: _offer(one, b.get_global_rect()))
		row.add_child(b)
		_let.append(b)
	_time = Control.new()
	_time.custom_minimum_size.y = TIME
	_time.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_time.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_time.draw.connect(_draw_time)
	_time.gui_input.connect(_time_input)
	all.add_child(_time)
	_foot = look.flow(8)
	all.add_child(_foot)
	_button_rows.append(_foot)
	for one in _button_rows:
		one.sort_children.connect(_make_room, CONNECT_DEFERRED)

	side = look.column(0)
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.visible = false
	_ask_box = look.column(6)
	side.add_child(_ask_box)
	_call_box = look.column(6)
	side.add_child(_call_box)
	_above_box = look.column(6)
	side.add_child(_above_box)
	side.add_child(parts.padded(look.heading(_say("happened"), look.SOFT), 16, 14, 16, 6))
	_happened = look.column(2)
	_scroll = parts.scroll(parts.padded(_happened, 8, 0, 6, 8))
	side.add_child(_scroll)
	side.add_child(look.rule())
	_still_head = look.heading(_say("waiting"), look.SOFT)
	side.add_child(parts.padded(_still_head, 16, 12, 16, 6))
	_still = look.column(8)
	_below = parts.scroll(parts.padded(_still, 16, 0, 12, 10))
	_below.size_flags_vertical = Control.SIZE_FILL
	_below.custom_minimum_size.y = LOW
	side.add_child(_below)


func _make_room() -> void:
	_time.custom_minimum_size.y = TIME - (LOWER if window._is_narrow else 0.0)
	var high := HIGH - (LOWER if window._is_narrow else 0.0)
	for row in _button_rows:
		high += 40.0 * maxi(row.get_line_count() - 1, 0)
	# The map above keeps enough room to see who is where. With large text the last rows are further down.
	high = minf(high, maxf(window._root.size.y - 100.0 - MAP_LEAST, 180.0))
	if custom_minimum_size.y != high:
		custom_minimum_size.y = high


# --- Beginning and ending ------------------------------------------------------------------------

## False if the mission has a mistake, so that nothing can be played.
func open(with := {}, called := "") -> bool:
	# A new one goes by the way, an older one by the time it was kept with.
	plan = {"travel": "distance" if called == "" and not with.has("travel") else "0:30", "seed": 1, "then": [], "answers": {}, "chosen": {}}.merged(with.duplicate(true) if not with.is_empty() else window.missions.for_dry_run(), true)
	test = called
	_left_open = {}
	for talk in mission.all_of("talks"):
		if called != "" and not plan.answers.has(talk):
			_left_open[talk] = true
	_reader = null
	if above == null:
		above = window.late.call("dry_above").new()
		above.dry = self
		above.box = _above_box
	if not _take_mission():
		return false
	on = true
	visible = true
	side.visible = true
	_begin(0.0)
	return true


func close() -> void:
	on = false
	visible = false
	side.visible = false
	play(false)
	if above != null:
		above.let_go()
	if _sound != null:
		_sound.let_go()
	if run != null:
		run.finish()
	run = null
	_forget_review()
	_reader = null
	_rows = []
	_tracks = {}
	_times = {}


func _take_mission() -> bool:
	var made: Dictionary = window.files.to_play(window.desk.edits.scenario)
	if not made.wrong.is_empty():
		return false
	_reader = made.reader
	# What was planned for somebody who is gone now can't happen any more.
	var all: Array = plan.then
	plan.then = []
	var expect: Variant = plan.get("expect")
	plan.erase("expect")
	for x in all:
		plan.then.append(x)
		if not window.tests.mistakes(plan, _reader).is_empty():
			plan.then.pop_back()
	if not window.tests.mistakes(plan, _reader).is_empty():
		for key in ["answers", "chosen", "seats"]:
			var had: Variant = plan.get(key)
			plan[key] = {}
			for n in had if had is Dictionary else {}:
				plan[key][n] = had[n]
				if not window.tests.mistakes(plan, _reader).is_empty():
					plan[key].erase(n)
	if expect != null:
		plan["expect"] = expect
		if not window.tests.mistakes(plan, _reader).is_empty():
			plan.erase("expect")
	return true


## The mission has another name for somebody, or changed otherwise.
func renamed(part: String, from: String, to: String) -> void:
	if on:
		plan = window.desk.edits.mentions.renamed_in_dry_run(plan, part, from, to)


func changed() -> void:
	_late = on


func _begin(up_to: float) -> void:
	if run != null:
		run.finish()
	run = window.tests.begin_run(_reader, plan)
	_ended = false
	_by_itself = null
	_outcome = ""
	_forget_review()
	_goal = up_to
	_next_from = -1
	_owed = 0.0
	_tracks = {}
	_times = {}
	_tracked = 0.0
	_rows = []
	_read_to = 0
	_question = {}
	_waiting_known = -9.0
	_step()
	_fill()


# --- Time ----------------------------------------------------------------------------------------

func play(now: bool) -> void:
	_by_itself = null
	playing = now and on and not _ended
	_play.text = _say("pause" if playing else "play")
	if playing:
		_next_from = -1
		if _sound == null:
			_sound = window.late.call("dry_sound").new()
			_sound.window = window
			_sound.dry = self
			add_child(_sound)


func to_start() -> void:
	play(false)
	_begin(0.0)


## Plays the players' part as well, from goal to goal until the mission is over. What it does goes into the plan like
## everything else. What the maker let happen before stays. If players lead both sides, it plays for `whose`, or else the first.
func play_through(whose := "") -> void:
	play(false)
	if whose == "":
		# After a change in the mission or another choice, the last one's way would be in the way of this one.
		plan.then = plan.then.filter(func(x: Dictionary) -> bool: return not _of_through.any(func(one: Dictionary) -> bool: return is_same(one, x)))
		_of_through = []
		_before_through = plan.duplicate(true)
		_won_after = {}
	elif not _before_through.is_empty():
		plan = _before_through.duplicate(true)      # without what the other side did
	var script: GDScript = window.late.call("story/play_through.gd")
	script.answer_all({"talks": mission.all_of("talks")}, plan)
	_left_open = {}
	_begin(0.0)
	_by_itself = script.new()
	_by_itself.side = whose
	_by_itself.setup(run)
	_goal = INF
	_fill()


# What came of it, in a sentence at the bottom and point by point on the right.
func _tell_outcome() -> void:
	var report: Dictionary = run.engine.report()
	var led: Array = mission.led_by_players()
	var whose: String = _by_itself.side if _by_itself != null and led.size() > 1 else ""
	var won: bool = report.result == "won" if whose == "" else report.winner == whose
	_is_won = won
	if report.ended and whose != "":
		_outcome = _say("through_won_side" if won else "through_lost_side" if report.winner != "" else "through_nobody_side", {"time": look.clock(run.t), "side": mission.title("sides." + whose), "winner": mission.title("sides." + str(report.winner))})
	elif report.ended and report.result == "won":
		_outcome = _say("through_won" if report.ending == "won" else "through_won_as", {"time": look.clock(run.t), "how": mission.shown("ending", report.ending)})
	elif report.ended:
		_outcome = _say("through_lost", {"time": look.clock(run.t), "how": mission.shown("ending", report.ending)})
	else:
		var open: Array = report.goals.keys().filter(func(n: String) -> bool: return report.goals[n] == "open" and (whose == "" or window.parts.same(mission.entry("goals." + n).get("side", whose), whose)))
		_outcome = _say("through_stuck", {"goals": ", ".join(open.slice(0, 3).map(func(n: String) -> String: return mission.title("goals." + n)))}) if not open.is_empty() else _say("through_no_end")
	_shows = [{"text": _outcome, "colour": look.GOOD if won else look.WARN, "weight": 640}]
	if whose != "" and won:
		_won_after[whose] = run.t
	# How far they are apart says at once whether the mission is fair.
	var could: Array = led.filter(func(n: String) -> bool: return _won_after.has(n)) if whose != "" else []
	for other in could.slice(1):
		_shows.append({"text": _say("through_both", {"a": mission.title("sides." + could[0]), "a_time": look.clock(_won_after[could[0]]), "b": mission.title("sides." + other), "b_time": look.clock(_won_after[other])}), "colour": look.INK})
	for other in led:
		if whose != "" and other != whose and not _won_after.has(other):
			_shows.append({"text": _say("through_for", {"side": mission.title("sides." + other)}), "colour": look.ACCENT, "press": play_through.bind(other)})
	var fight := _fight()
	if fight != "":
		_shows.append({"text": fight, "colour": look.SOFT})
	var review: GDScript = window.late.call("story/review.gd")
	for one in review.passed_nobody(run.s, report, _tracks):
		_shows.append({"text": _say("passed_nobody", {"who": _who(one.group), "far": "%d m" % (roundi(one.far / 10.0) * 10)}), "colour": look.WARN, "id": "groups." + one.group})
	var little: Array = review.little_time(run.s, report, func(n: String) -> bool: return _by_itself != null and _by_itself.loses(n))
	if not little.is_empty():
		var starts: Array = mission.ids("triggers").filter(func(id: String) -> bool: return JSON.stringify(mission.entry(id).get("do")).contains('"countdown":%s' % JSON.stringify(little[0])))
		_shows.append({"text": _say("little_time", {"clock": mission.title("values." + little[0]), "left": look.clock(little[1])}), "colour": look.WARN, "id": starts[0] if not starts.is_empty() else "values." + little[0]})
	var more := false
	for q in review.silences(run.seen, plan, run.t):
		_shows.append({"text": _say("silence_more" if more else "silence", {"from": look.clock(q.from), "to": look.clock(q.to)}), "colour": look.WARN, "at": q.from, "button": _say("speak"), "does": _break_silence.bind(q.from, q.to)})
		more = true
	for one in review.no_way(run.seen):
		_shows.append({"text": _line(one), "colour": look.WARN, "at": one.t})
	_idle_plan = review.idle(plan)
	# Long enough to see whether anything comes of it, and no longer.
	_idle_plan["minutes"] = minf(float(_idle_plan.get("minutes", INF)), ceilf(run.t / 60.0) * 2.0 + 5.0)
	_idle = window.tests.begin_run(_reader, _idle_plan)
	# Whoever comes once everything is settled is never fought.
	_warns = false
	if report.ended and report.result == "won" and report.decided >= 0.0:
		for one in run.seen:
			if one.has("runs") and one.t >= report.decided - 0.5 and window.quick.brings_enemies("events." + str(one.runs)):
				_outcome = _say("through_too_late", {"trigger": mission.title("events." + str(one.runs))})
				_warns = true
				_shows.insert(1, {"text": _outcome, "colour": look.WARN, "id": "events." + str(one.runs)})
				return
	# Somebody is ordered to go as the last goal is done, and the battle is over in the same moment.
	if report.ended and report.result == "won" and report.decided >= 0.0:
		for one in run.seen:
			var id := "events." + str(one.get("runs"))
			var trigger: Variant = mission.entry(id) if one.has("runs") and one.t >= report.decided - 0.5 else null
			if trigger is Dictionary and trigger.get("when") is Dictionary and trigger.when.get("done") is String and window.quick.makes_go(id):
				_shows.insert(1, {"text": _say("through_too_late", {"trigger": mission.title(id)}), "colour": look.WARN, "id": id, "button": look.say("map.goal.next"), "does": _next_goal.bind(trigger.when.done)})
				break
	# Those that lose something are left alone on purpose.
	var never: Array = report.never_ran.filter(func(n: String) -> bool: return _by_itself == null or not _by_itself.loses(n))
	# One that everything was ready for, such as an answer just given, had only no time left.
	if won and report.ended:
		for n in never:
			var why: Dictionary = run.engine.why_not(n)
			if not why.conditions.is_empty() and why.conditions.all(func(one: Dictionary) -> bool: return one.met) and not mission._yes(mission.entry("events." + n).get("off")):
				_outcome = _say("through_no_time", {"trigger": mission.title("events." + n)})
				_warns = true
				_shows.insert(1, {"text": _outcome, "colour": look.WARN, "id": "events." + n})
				return
	if not never.is_empty():
		_outcome += " " + _say("through_never" if never.size() > 1 else "through_never_one", {"count": never.size()})
		_shows.append({"text": _say("never_ran"), "colour": look.SOFT, "weight": 640})
		for n in never.slice(0, MOST_WAITING):
			_shows.append({"text": mission.title("events." + n), "colour": look.ACCENT, "id": "events." + n})
			var missed: Dictionary = review.missed(run.s, run.s.events.get(n), _tracks)
			if not missed.is_empty():
				var late: bool = report.ended and _was_coming(missed.place)
				_shows.append({"text": _say("missed_late" if late else "missed", {"who": _who(missed.who), "place": mission.title("places." + missed.place), "far": "%d m" % maxi(5, roundi(missed.far / 5.0) * 5)}),
					"colour": look.WARN, "id": "places." + missed.place})


func _next_goal(goal: String) -> void:
	window.leave_dry_run()
	window.quick.ask_goal_after.call_deferred("goals." + goal)


# Whether somebody was still on their way there when it ended. Then the place is right and the time is short.
func _was_coming(place: String) -> bool:
	var sent := {}
	for x in plan.then:
		if x is Dictionary and x.get("walk") is String:
			sent[x.walk] = x.get("to")
	return sent.keys().any(func(n: String) -> bool: return sent[n] is String and sent[n] == place and run.groups.has(n) and run.is_walking(n))


# What the dry run can't know. It says at least who meets whom, counting everybody who was on the field by now.
func _fight() -> String:
	var led: Array = mission.led_by_players()
	var has := {true: [0, 0], false: [0, 0]}                 # ours or not: [men, vehicles]
	for n in run.s.get("groups", {}):
		if run.engine.about_group(n).get("is", "") in ["here", "comes", "removed"]:
			var group: Dictionary = run.s.groups[n]
			for unit in group.get("units", []):
				has[group.side in led][int(mission.is_vehicle(unit))] += 1 if mission.is_vehicle(unit) else mission.men_in(unit)
	return _say("fight", {"ours": _force(has[true]), "theirs": _force(has[false])}) if led.size() == 1 and has[true] != [0, 0] and has[false] != [0, 0] else ""


func _force(has: Array) -> String:
	var out := []
	for i in 2:
		if has[i] > 0:
			out.append(_say(["men", "vehicles"][i] if has[i] > 1 else ["man", "vehicle"][i], {"count": has[i]}))
	return out[0] if out.size() == 1 else _say("and", {"a": out[0], "b": out[1]})


# The run in which the players do nothing goes on beside everything else, and its answer comes in when it's there.
func _go_on_idle(until: int) -> void:
	while _idle.is_running():
		if Time.get_ticks_msec() >= until:
			return
		_idle.step()
		if not _idle.is_running() and _idle.wait_for_clocks(LONGEST_IDLE):      # "Time is up" is how most of them end
			continue
	var result: String = window.late.call("story/review.gd").idle_result(_idle.s, _idle.engine.report(), _idle.seen)
	if result == "lost" and mission.led_by_players().size() > 1:
		result = "nobody"
	_shows.insert(1, {"text": _say("idle_" + result, {"time": look.clock(_idle.t)}), "colour": look.WARN if result == "won" else look.SOFT})
	_idle.finish()
	_idle = null
	_fill_waiting()


func _forget_review() -> void:
	_shows = []
	if _idle != null:
		_idle.finish()
	_idle = null


func _fill_review() -> void:
	for one in _shows:
		var words := _words(one.text, one.colour, one.get("weight", 500))
		_still.add_child(words)
		if one.has("does"):
			var row: HBoxContainer = look.row(0)
			row.add_child(parts.button(one.button, one.does))
			_still.add_child(row)
		if not one.has("id") and not one.has("at") and not one.has("press"):
			continue
		words.mouse_filter = Control.MOUSE_FILTER_STOP
		words.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		words.tooltip_text = _say("through_for_tip" if one.has("press") else "go_there" if one.has("at") else "open_it")
		words.mouse_entered.connect(func() -> void: words.modulate = Color(1.3, 1.3, 1.3))
		words.mouse_exited.connect(func() -> void: words.modulate = Color.WHITE)
		if one.has("press"):
			words.gui_input.connect(func(event: InputEvent) -> void:
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					one.press.call_deferred())
		elif one.has("id"):
			words.gui_input.connect(_open_on_click.bind(one.id))
		else:
			words.gui_input.connect(func(event: InputEvent) -> void:
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					_look_at_time.call_deferred(one.at))


func _fit_review() -> void:
	await get_tree().process_frame
	if not _shows.is_empty():
		_below.custom_minimum_size.y = clampf(_still.get_combined_minimum_size().y + 12.0, LOW, maxf(LOW, side.size.y * 0.5))


# Back to a moment, and what the run has shown stays beside it.
func _look_at_time(at: float) -> void:
	var kept := _shows
	go_to(at)
	_shows = kept
	_fill_waiting()


## On to the next thing that is seen.
func next() -> void:
	if _ended or run == null:
		return
	play(false)
	_goal = -1.0
	_next_from = run.seen.size()


func go_to(t: float) -> void:
	play(false)
	_next_from = -1
	t = maxf(0.0, t)
	if t < run.t:
		_begin(t)
	else:
		_goal = t


func is_working() -> bool:
	return _goal >= 0.0 or _next_from >= 0


func go_on(seconds: float) -> void:
	if not on:
		return
	if _late and not window.hands_busy():
		_late = false
		var t: float = run.t if _goal < 0.0 or is_inf(_goal) else maxf(run.t, _goal)
		if _take_mission():
			_begin(t)
		else:
			play(false)
			window.toast(_say("broken"), 7.0)
	var until := Time.get_ticks_msec() + BUDGET
	if _idle != null:
		_go_on_idle(until)
	if _ended or not is_working() and not playing:
		return
	_owed = minf(_owed + seconds * speed, 2.0 * speed) if playing else 0.0
	while Time.get_ticks_msec() < until and not _ended:
		if _goal >= 0.0:
			if run.t >= _goal - 0.05:
				_goal = -1.0
				break
			_step()
		elif _next_from >= 0:
			_step()
			if run.seen.size() > _next_from:
				_next_from = -1
				break
		elif _owed >= run.STEP and playing:
			_owed -= run.STEP
			_step()
		else:
			break
	_fill()


func _step() -> void:
	if not run.is_running():
		_ended = true
		if _by_itself != null:
			_tell_outcome()
		_goal = -1.0
		_next_from = -1
		play(false)
		return
	run.step()
	if _by_itself != null:
		var had: int = plan.then.size()
		_by_itself.go_on(plan)
		_of_through.append_array(plan.then.slice(had))
	if run.t - _tracked >= TRACK_EVERY:
		_tracked = run.t
		for n in run.groups:
			_track(n)
	while _read_to < run.seen.size():
		_take(run.seen[_read_to])
		_read_to += 1


func _track(n: String) -> void:
	if not run.groups[n].at is Array or run.groups[n].at[0] > 1e5:
		return
	var p := Vector2(run.groups[n].at[0], run.groups[n].at[1])
	if not _tracks.has(n):
		_tracks[n] = PackedVector2Array([p])
		_times[n] = PackedFloat32Array([run.t])
	elif _tracks[n][-1].distance_to(p) > 2.0 and _tracks[n].size() < 2000:
		_tracks[n].append(p)
		_times[n].append(run.t)


# Where a group that players lead was on its way at that time: [its name, the point], or [] if nobody was far from where they
# stood when the silence began.
func _on_the_way(from: float, at: float) -> Array:
	var led: Array = mission.led_by_players()
	for n in _times:
		if not run.s.groups.has(n) or not run.s.groups[n].side in led:
			continue
		var last: int = _times[n].bsearch(at) - 1
		var first: int = maxi(0, _times[n].bsearch(from) - 1)
		if last >= 0 and last + 1 < _tracks[n].size() and _tracks[n][last].distance_to(_tracks[n][first]) > FAR_ENOUGH:
			return [n, _tracks[n][last]]
	return []


# In the middle of a long silence somebody speaks: where the players come past then, or after that time.
func _break_silence(from: float, to: float) -> void:
	var at := (from + to) * 0.5
	var where := _on_the_way(from, at)
	window.ask_for_text(_say("speak_there" if not where.is_empty() else "speak_then", {"who": _who(where[0]) if not where.is_empty() else "", "at": look.clock(at)}), "", look.say("map.ok"), func(text: String) -> void:
		window.leave_dry_run()
		window.quick.speak(text, where, at))




# --- What happened, in words ---------------------------------------------------------------------

func _take(what: Dictionary) -> void:
	if what.has("runs"):
		_rows.append({"t": what.t, "id": "events." + what.runs, "title": mission.title("events." + what.runs), "lines": []})
		return
	if what.has("you"):
		if what.you.has("above"):
			_last_from_above = what.you
		_rows.append({"t": what.t, "you": what.you, "title": told(what.you) if what.you.has("above") else _say("you", {"what": told(what.you)}), "lines": []})
		return
	if what.has("ask") and what.answer == null and not _left_open.has(what.talk) and (_goal < 0.0 or _asked_again == what.talk):
		_question = what
		_asked_again = ""
		_goal = -1.0
		play(false)
	var text := _line(what)
	if text == "":
		return
	# An answer goes below its question, not to the trigger that has begun because of it.
	if what.has("answered"):
		for i in range(_rows.size() - 1, maxi(-1, _rows.size() - 4), -1):
			if _rows[i].has("asked"):
				_rows[i].lines.append(text)
				return
	if _rows.is_empty() or what.t - _rows[-1].t > 1.0 or _rows[-1].has("end") or not _is_of(_rows[-1], what):
		_rows.append({"t": what.t, "title": "", "lines": []})
	_rows[-1].lines.append(text)
	if what.has("ask") and what.answer != null:
		_rows[-1]["asked"] = what.talk
	if what.has("end"):
		_rows[-1]["end"] = true
		_rows[-1]["still_open"] = window.late.call("story/review.gd").left_open(run.s, run.engine.report())


# Whether this can come from the trigger of that row. A line of a talk that another trigger began, or a goal that players reached just
# then, gets a row of its own. A trigger with blanks, lists or steps of one's own may do anything.
func _is_of(row: Dictionary, what: Dictionary) -> bool:
	var name: String = str(what.talk) if what.has("line") or what.has("ask") else (str(what.goal) if what.has("goal") else (str(what.order.group) if what.has("order") else ""))
	if name == "" or not row.has("id"):
		return true
	var trigger: Variant = mission.entry(row.id)
	if not trigger is Dictionary or not trigger.get("do") is Array:
		return true
	var words := JSON.stringify(trigger.do)
	return words.contains("\"%s\"" % name) or words.contains("\"$") or not mission.all_of("own_steps").is_empty() and mission.all_of("own_steps").keys().any(func(n: Variant) -> bool: return words.contains("\"%s\"" % n)) or mission.all_of("lists").keys().any(func(n: Variant) -> bool: return words.contains("\"%s\"" % n))


func _line(what: Dictionary) -> String:
	if what.get("dropped") == false or _is_own_accord(what):
		return ""
	var tell: RefCounted = window.tell
	if what.has("above"):
		return above.line(what, _last_from_above)
	if not _rows.is_empty() and _rows[-1].get("you", {}).has("above") and what.t - _rows[-1].t < 0.5 and above.is_said_already(what, _rows[-1].you):
		return ""
	if what.has("line"):
		return "%s: “%s”" % [what.by, what.line]
	if what.has("unsaid"):
		return _say("unsaid", {"who": mission.read(str(what.by)), "line": mission.read(str(what.unsaid))})
	if what.has("card"):
		return "“%s”" % what.card
	if what.has("ask"):
		_choices = what.choices
		return _say("asks", {"text": what.ask})
	if what.has("answered"):
		return _say("answered", {"what": _choices[what.answered - 1] if what.answered <= _choices.size() else str(what.answered)})
	if what.has("goal"):
		var key := "goal_" + str(what.state)
		var for_side: String = mission.about("goals." + what.goal)
		return _say(key, {"goal": mission.title("goals." + what.goal) + (" (%s)" % for_side if for_side != "" else "")}) if look.words.has("map.dry." + key) else ""
	if what.has("order"):
		var step := {"order": what.order.group, "do": what.order["do"]}
		for key in ["place", "along", "vehicle"]:
			if what.order.has(key):
				step[key] = what.order[key]
		return _as_sentence(tell.plain(tell.step(step, "")))
	if what.has("call"):
		return _say("call_" + what.state, {"what": what.call if what.call != "" else mission.title("events." + what.event)})
	if what.has("does"):
		return _as_sentence(tell.plain(tell.step(what.does, "")))
	if what.has("fell"):
		return _say("dies" if what.dead else "is_wounded", {"who": _who(what.fell)})
	if what.has("learned"):
		return _say({"seen": "sees", "heard": "hears", "no": "forgets"}[what.how], {"who": _who(what.learned), "what": _who(what.what)})
	if what.has("protected"):
		return _say("protected", {"who": _who(what.protected)})
	if what.has("away"):
		return _say("away", {"who": _who(what.away)})
	if what.has("hunts"):
		return _say("hunts", {"who": _who(what.hunts), "what": _who(what.what)})
	if what.has("no_way"):
		return _say("no_way", {"who": _who(what.no_way), "to": _where_to(what.get("to"))})
	if what.has("trouble"):
		return window.named(what.trouble)
	if what.has("end"):
		var text := _say("ends", {"how": mission.shown("ending", what.end)})
		if what.winner != null:
			text = _say("ends_for", {"how": mission.shown("ending", what.end), "side": mission.shown("side", what.winner)})
		return text + (" " + what.why if what.why != "" else "")
	return window.named(str(what.get("text", "")).trim_prefix("(").trim_suffix(")"))


# Whoever leads a group is said again whenever it comes onto the field. Only what a trigger changed is worth a line.
func _is_own_accord(what: Dictionary) -> bool:
	if not what.has("does") or not what.does.has("owner"):
		return false
	return _rows.is_empty() or not _rows[-1].has("id") or not JSON.stringify(mission.entry(_rows[-1].id)).contains("\"owner\":")


static func _as_sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


## One line of a plan in words: "the Patrol falls".
func told(x: Dictionary) -> String:
	if x.has("above"):
		return above.told(x)
	for word in ["kill", "put", "walk", "die", "wound", "capture", "notice", "shoot_at", "run_low", "ruin"]:
		if x.has(word):
			var with := {"who": _who(x[word]), "count": int(x.get("leave", 0)), "what": _who(x.get("what", "")), "place": mission.shown("place", x.get("place", x.get("ruin", ""))), "to": _where_to(x.get("to"))}
			var key: String = word
			if word == "kill" and int(x.get("leave", 0)) > 0:
				key = "leave"
			elif word == "notice":
				key = {"no": "forget", "heard": "hear"}.get(x.get("how", "seen"), "notice")
			return _say("you_" + key, with)
	return _say("you_call", {"what": mission.title("events." + x.call)}) if x.has("call") else ""


func _where_to(to: Variant) -> String:
	if to is String:
		return mission.title("places." + to) if mission.entry("places." + to) != null else _group(to)
	return "%d, %d" % to if to is Array and to.size() == 2 else ""


# --- What the maker lets happen ------------------------------------------------------------------

## It happens now, and the plan has it for the next time.
func let(x: Dictionary) -> void:
	if run == null or _ended:
		return
	var at := ceili(run.t - 0.001)
	x["at"] = "%d:%02d" % [at / 60, at % 60]
	plan.then.append(x)
	run.add(x)
	var went_on := playing
	_goal = at + REACTS
	play(went_on)


func forget(x: Dictionary) -> void:
	plan.then.erase(x)
	if x.has("as"):        # nobody can say anything about those who don't come now
		plan.then = plan.then.filter(func(y: Dictionary) -> bool: return not NAMES_GROUPS.any(func(key: String) -> bool: return y.get(key) is String and y[key] == x["as"]))
	_begin(run.t)


# Which step of that row's trigger ends the mission, or -1 if it lies inside of another step.
func _at_the_end(row: Dictionary) -> int:
	var trigger: Variant = mission.entry(row.get("id", ""))
	if trigger is Dictionary and trigger.get("do") is Array:
		for i in trigger.do.size():
			if trigger.do[i] is Dictionary and trigger.do[i].has("end"):
				return i
	return -1


# Players win and still read a goal as open. So the trigger that ends the mission says first that it's done.
func _finish_goal(row: Dictionary, goal: String) -> void:
	var at := _at_the_end(row)
	if at < 0:
		return
	var steps: Array = mission.entry(row.id).do.duplicate(true)
	steps.insert(at, {"finish": goal})
	mission.change(row.id, {"do": steps}, _say("finish_goal"))


## Back to the question, for another answer than the one in the plan, also after "Play it through".
func ask_again(talk: String, t: float) -> void:
	plan.answers.erase(talk)
	_left_open.erase(talk)
	_asked_again = talk
	play(false)
	_begin(t + 1.0)


func answer(number: int) -> void:
	var talk: String = _question.talk
	if number > 0:
		plan.answers[talk] = number
	else:
		_left_open[talk] = true
	_question = {}
	_begin(run.t)


## What a group is called, also one that somebody above has brought in.
func _group(n: String) -> String:
	return mission.title("groups." + n) if mission.entry("groups." + n) != null else above.title_of(n)


func _who(n: Variant) -> String:
	return above.title_of(n) if n is String and (run != null and run.groups.has(n) and mission.entry("groups." + n) == null or not above.line_of(n).is_empty()) else mission.shown("who", n)


func _side_of(n: String) -> String:
	return mission.side_of("groups." + n) if mission.entry("groups." + n) != null or run == null else str(run.s.groups.get(n, {}).get("side", ""))


# As `drawn` in mission.gd, for a group that only this run knows.
func _on_map(n: String) -> Dictionary:
	if mission.entry("groups." + n) != null:
		return mission.drawn("groups." + n)
	var units: Array = run.s.groups[n].units
	var kind: String = mission.kind_of_unit(units[0])
	return {"kind": kind, "side": _side_of(n), "more": units.size() - 1, "waits": false, "star": false, "slot": 0, "rides": false, "base": str(mission.kind_of_unit(kind))}


## The groups that are on the field: [[name, title, small words], ...].
func _there(without := "") -> Array:
	var out := []
	for n in run.groups:
		if n != without and run.groups[n].men + run.groups[n].vehicles > 0:
			out.append([n, _group(n), "%d" % _count(n), mission.title("sides." + _side_of(n))])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[3] < b[3] if a[3] != b[3] else a[1] < b[1])
	return out


func _count(n: String) -> int:
	var g: Dictionary = run.groups[n]
	return g.vehicles if run.s.groups[n].get("counted_in") == "vehicles" else g.men


func _at_start(n: String) -> int:
	var g: Dictionary = run.groups[n]
	return g.vehicles_at_start if run.s.groups[n].get("counted_in") == "vehicles" else g.men_at_start


func _choose(near: Rect2, all: Array, done: Callable) -> void:
	play(false)
	if all.is_empty():
		window.toast(_say("nobody"))
		return
	# One list opens out of another, so the first has to be gone.
	(func() -> void: window.blank.choose_from(near, all, look.say("map.list.search"), done)).call_deferred()


func _offer(what: String, near: Rect2) -> void:
	if _ended or run == null:
		return
	match what:
		"notice":
			_choose(near, _there(), func(n: String) -> void: _choose_noticed(near, n))
		"lose":
			_choose(near, _there(), func(n: String) -> void: _choose(near, _losses(n), let))
		"person":
			var all := []
			for n in run.s.get("people", {}):
				if run.person(n) in ["well", "wounded"]:
					all.append([n, mission.shown("person", n), mission.about("people." + n) if mission.entry("people." + n) != null else ""])
			_choose(near, all, func(n: String) -> void: _choose(near, _fates(n), let))
		"more":
			_choose(near, _there() + _may_come_down(), func(n: Variant) -> void:
				if n is Dictionary:
					let(n)
				else:
					open_group(near, n))


# The places of which a trigger asks whether the buildings there still stand.
func _may_come_down() -> Array:
	var asked := JSON.stringify([run.s.get("events", {}), run.s.get("own_steps", {})])
	return run.s.get("places", {}).keys().filter(func(n: String) -> bool: return asked.contains("\"ruined\":\"%s\"" % n) and not run.ruined(n)).map(func(n: String) -> Array:
		return [{"ruin": n}, told({"ruin": n}), "", mission.shown("place", n)])


func _losses(n: String) -> Array:
	var now := _count(n)
	var out := [[{"kill": n}, _say("lose_all"), "", _group(n)]]
	for leave in [ceili(now * 0.75), ceili(now * 0.5), ceili(now * 0.25), 1]:
		if leave > 0 and leave < now and not out.any(func(one: Array) -> bool: return one[0].get("leave") == leave):
			out.append([{"kill": n, "leave": leave}, _say("lose_to", {"count": leave, "of": now}), "", _group(n)])
	return out


func _fates(n: String) -> Array:
	var who: String = mission.shown("person", n)
	var out := [[{"die": n}, _say("fate_die"), "", who]]
	if run.person(n) == "well":
		out.append_array([[{"wound": n}, _say("fate_wound"), "", who], [{"capture": n}, _say("fate_capture"), "", who], [{"shoot_at": n, "for": "0:10"}, _say("fate_shoot_at"), "", who]])
	return out


func _choose_noticed(near: Rect2, n: String) -> void:
	var mine: String = _side_of(n)
	var others := _there(n)
	others.sort_custom(func(a: Array, b: Array) -> bool: return _is_with(a[0], mine) < _is_with(b[0], mine))
	_choose(near, others.map(func(one: Array) -> Array: return [one[0], _say("notices_whom", {"what": one[1]}), "", _say("notices", {"who": _group(n)})]),
		func(what: String) -> void: let({"notice": n, "what": what}))


func _is_with(n: String, a_side: String) -> int:
	return int(_side_of(n) == a_side)


## Everything that can happen to one group.
func open_group(near: Rect2, n: String) -> void:
	if run == null or _ended or not run.groups.has(n) or _count(n) == 0:
		return
	var who: String = _group(n)
	var all := _losses(n)
	all.append(["notices", _say("group_notices"), "", who])
	all.append(["noticed", _say("group_noticed"), "", who])
	all.append(["forget", _say("group_forgets"), "", who])
	all.append([{"shoot_at": n, "for": "0:10"}, _say("fate_shoot_at"), "", who])
	all.append([{"capture": n}, _say("fate_capture"), "", who])
	all.append(["walk", _say("group_walk"), "", who])
	all.append(["put", _say("group_put"), "", who])
	for person in run.s.groups[n].get("people", []):
		if run.person(person) == "well":
			all.append_array(_fates(person))
	_choose(near, all, _choose_more.bind(near, n))


func _choose_more(x: Variant, near: Rect2, n: String) -> void:
	if x is Dictionary:
		let(x)
	elif x == "notices":
		_choose_noticed(near, n)
	elif x == "noticed":
		_choose(near, _there(n), func(by: String) -> void: let({"notice": by, "what": n}))
	elif x == "forget":
		_choose(near, _there(n), func(what: String) -> void: let({"notice": n, "what": what, "how": "no"}))
	elif x in ["put", "walk"]:
		var places: Array = mission.ids("areas").map(func(id: String) -> Array: return [mission.name_of(id), mission.title(id), ""])
		_choose(near, places, func(place: String) -> void: let({"put": n, "place": place} if x == "put" else {"walk": n, "to": place}))


# --- On the map ----------------------------------------------------------------------------------

## What `map_view.gd` draws instead of the plan: every group where it is now.
func things(usual: Array) -> Array:
	var out: Array = usual.filter(func(thing: Array) -> bool: return thing[1] != "groups")
	var crowd := {}
	var brought: Array = run.groups.keys().filter(func(n: String) -> bool: return mission.entry("groups." + n) == null) if run != null else []
	for id in mission.ids("groups") + brought.map(func(n: String) -> String: return "groups." + n):
		var n: String = mission.name_of(id)
		var e: Dictionary = _on_map(n)
		var there: bool = run != null and run.groups.has(n)
		if there:
			var at: Array = run._where(n)
			if at[0] > 1e5 or run.groups[n]["in"] != "":
				continue
			e["at"] = at.duplicate()
			e["waits"] = false
			e.erase("facing")
		elif not e.has("at") or not e.waits or run != null and (_tracks.has(n) or run.engine.about_group(n).get("is") == "left_out"):
			continue
		var spot := Vector2i(Vector2(e.at[0], e.at[1]) / 3.0)
		e["slot"] = crowd.get(spot, 0)
		crowd[spot] = e.slot + 1
		out.append([id, "groups", e, "ghost" if not there or _count(n) == 0 else ""])
	return out


func name_of(id: String, usual: String) -> String:
	var n: String = mission.name_of(id)
	if mission.part_of(id) == "groups" and mission.entry(id) == null:
		usual = _group(n)
	if mission.part_of(id) == "groups" and run != null and run.groups.has(n) and _count(n) < _at_start(n):
		return _say("left", {"who": usual, "count": _count(n)})
	return usual


func draw_ways(sheet: Control) -> void:
	if run == null:
		return
	var view: Control = window.view
	if _held != "" and _moved > 4.0 and run.groups.has(_held):
		var from: Vector2 = view.to_screen(Vector2(run._where(_held)[0], run._where(_held)[1]))
		sheet.draw_dashed_line(from, _to, look.ACCENT, 2.0, 7.0, true, true)
		sheet.draw_circle(_to, 5.0, look.ACCENT, false, 2.0, true)
	var to: Transform2D = view.put()
	for n in _tracks:
		var line: PackedVector2Array = to * _tracks[n]
		var colour: Color = window.symbols.side_colour(_side_of(n))
		var left := 0.0
		for i in line.size() - 1:
			var long := line[i].distance_to(line[i + 1])
			while left < long:
				sheet.draw_circle(line[i].move_toward(line[i + 1], left), 1.9, Color(colour, 0.8), true, -1, true)
				left += 8.0
			left -= long
	var ways: Dictionary = run.ways()
	for n in ways:
		var line := PackedVector2Array()
		for p in ways[n]:
			line.append(to * Vector2(p[0], p[1]))
		if line.size() < 2 or line[0].distance_to(line[-1]) < 30.0 and line.size() == 2:
			continue
		var colour: Color = window.symbols.side_colour(_side_of(n))
		line[0] = line[0].move_toward(line[1], 24.0)
		sheet.draw_polyline(line, colour, 2.4, true)
		if line[-2].distance_to(line[-1]) > 1.0:
			window.symbols.head(sheet, line[-1], line[-2].direction_to(line[-1]), colour, 13.0)


## The mouse on the map: it is moved, made larger, and a click on a group asks what happens to it.
func map_input(event: InputEvent) -> bool:
	var view: Control = window.view
	if event is InputEventMouseMotion and _drag:
		_moved += event.relative.length()
		if _held != "" and run != null and run.groups.has(_held):
			_moved = maxf(_moved, _pressed_at.distance_to(event.position))
			_to = event.position
			view.refresh_mission()
		elif _moved > 4.0:
			view.pan(event.relative)
		return true
	if not event is InputEventMouseButton:
		return false
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				view.zoom_by(1.18 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18, event.position)
			return true
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				_drag = true
				_moved = 0.0
				# Whoever is pulled somewhere goes there. The others see to themselves or to triggers.
				_held = group_at(event.position) if event.button_index == MOUSE_BUTTON_LEFT and not _ended and not above.is_aiming() else ""
				_to = event.position
				_pressed_at = event.position
				return true
			var was_click := _drag and _moved <= 4.0
			_drag = false
			if _held != "" and not was_click:
				_lead(_held, event.position)
			_held = ""
			view.refresh_mission()
			if was_click and above.is_aiming():
				if event.button_index == MOUSE_BUTTON_LEFT:
					above.aim(_spot_at(event.position))
				else:
					above.stop_aiming()
				return true
			if was_click and event.button_index != MOUSE_BUTTON_MIDDLE:
				var n := group_at(event.position)
				if n != "":
					open_group(Rect2(view.global_position + event.position - Vector2(10, 10), Vector2(20, 20)), n)
			return true
	return false


func _lead(n: String, at: Vector2) -> void:
	if run == null or not run.groups.has(n):
		return
	var other := group_at(at)
	let({"walk": n, "to": other if other != "" and other != n else _spot_at(at)})


# The area that lies there, or the point.
func _spot_at(at: Vector2) -> Variant:
	var p: Vector2 = window.view.to_map(at)
	for id in mission.ids("areas"):
		var middle: Variant = run._middle(mission.name_of(id))
		if middle is Array and Vector2(middle[0], middle[1]).distance_to(p) <= float(run.s.places[mission.name_of(id)].get("radius", 30)):
			return mission.name_of(id)
	return [snappedf(p.x, 1.0), snappedf(p.y, 1.0)]


func group_at(at: Vector2) -> String:
	var all := things([])
	all.reverse()
	for thing in all:
		var box: Rect2 = window.symbols.group_box(thing[2], window.view.zoom)
		box.position += window.view.to_screen(Vector2(thing[2].at[0], thing[2].at[1]))
		if box.grow(4.0).has_point(at) and thing[3] == "":
			return mission.name_of(thing[0])
	return ""


func key(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_SPACE: play(not playing)
		KEY_RIGHT: next()
		KEY_HOME: to_start()
		KEY_F: window.view.fit(window.view.whole(), 24.0)
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: window.view.zoom_by(1.3, window.view.size * 0.5)
		KEY_MINUS, KEY_KP_SUBTRACT: window.view.zoom_by(1.0 / 1.3, window.view.size * 0.5)
		_: return false
	return true


# --- The line of time ----------------------------------------------------------------------------

func _span() -> float:
	var most := maxf(300.0, run.t * 1.15) if run != null else 300.0
	for x in plan.then:
		most = maxf(most, _seconds(x.at) * 1.1)
	return most


static func _seconds(text: String) -> float:
	return int(text.get_slice(":", 0)) * 60.0 + int(text.get_slice(":", 1))


func _x_of(t: float) -> float:
	return 8.0 + (_time.size.x - 16.0) * t / _span()


func _draw_time() -> void:
	if run == null or _time.size.x < 100.0:      # not laid out yet, and no step would be wide enough below
		return
	var font: Font = look.font(480)
	var y := 42.0
	var now := _x_of(run.t)
	_time.draw_line(Vector2(8, y), Vector2(_time.size.x - 8, y), Color(1, 1, 1, 0.16), 2.0)
	_time.draw_line(Vector2(8, y), Vector2(now, y), look.ACCENT, 2.0)
	var every := 60.0
	while _x_of(every) - _x_of(0.0) < 64.0:
		every *= 2.0 if every < 100.0 else 2.5
	var t := 0.0
	while t <= _span():
		_time.draw_line(Vector2(_x_of(t), y - 3), Vector2(_x_of(t), y + 3), Color(1, 1, 1, 0.25), 1.0)
		if _x_of(t) < _time.size.x - 36.0:
			_time.draw_string(font, Vector2(_x_of(t), 88), look.clock(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, look.FAINT)
		t += every
	var above := -99.0
	for x in plan.then:
		var at := _seconds(x.at)
		var to_come: bool = at > run.t
		_time.draw_circle(Vector2(_x_of(at), y), 5.0, Color(look.SOFT, 0.45 if to_come else 1.0), true, -1, true)
		if _x_of(at) > above:
			above = _write_time(font, Vector2(_x_of(at), 24), told(x), Color(look.SOFT, 0.6 if to_come else 1.0))
	var below := -99.0
	for row in _rows:
		if row.has("id"):
			_time.draw_circle(Vector2(_x_of(row.t), y), 5.0, look.ACCENT, true, -1, true)
			if _x_of(row.t) > below:
				below = _write_time(font, Vector2(_x_of(row.t), 64), row.title, look.INK)
	_time.draw_line(Vector2(now, 4), Vector2(now, 72), look.ACCENT, 2.0)


# Gives where the next one may begin.
func _write_time(font: Font, at: Vector2, text: String, colour: Color) -> float:
	var wide := minf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, 190.0)
	at.x = clampf(at.x - 5.0, 4.0, _time.size.x - wide - 4.0)
	while text.length() > 1 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > 190.0:
		text = text.trim_suffix("…").left(-1).strip_edges() + "…"
	_time.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, colour)
	return at.x + wide + 14.0


func _time_input(event: InputEvent) -> void:
	if run != null and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		go_to(floorf((event.position.x - 8.0) / maxf(1.0, _time.size.x - 16.0) * _span()))


# --- Filling the sides ---------------------------------------------------------------------------

var _drawn := []
var _filled := -1000          # when that was, by the clock of the computer

func _fill() -> void:
	if run == null:
		return
	_clock.text = look.clock(run.t)
	# On the way to a time, showing it ten times a second is enough to follow, and the rest of the time goes into the run. At the end
	# everything is shown.
	if is_working() and Time.get_ticks_msec() - _filled < 100:
		return
	_filled = Time.get_ticks_msec()
	_next.disabled = _ended
	for b in _let:
		b.disabled = _ended
	_play.disabled = _ended
	_time.queue_redraw()
	window.view.refresh_mission()
	_fill_calls()
	above.fill()
	var last: int = _rows[-1].lines.size() if not _rows.is_empty() else 0
	var now := [_rows.size(), last, _ended, _question.is_empty(), run.get_instance_id(), is_working()]
	if now != _drawn:
		_drawn = now
		_fill_rows()
		_fill_question()
		_fill_foot()
		_fill_waiting()
	elif run.t - _waiting_known > 1.0 and not is_working():
		_fill_waiting()


# Only what is new or has changed is made. While a run goes on as fast as it can, all 120 for each that came took longer than the run.
func _fill_rows() -> void:
	var shown: Array = _rows.slice(-MOST_ROWS)
	var had := _boxes
	_boxes = []
	var from := 0
	while from < had.size() and not (shown.size() > 0 and is_same(had[from].row, shown[0])):
		from += 1
	for i in shown.size():
		var old: Dictionary = had[from + i] if from + i < had.size() else {}
		var is_last := i == shown.size() - 1
		if old.is_empty() or not is_same(old.row, shown[i]) or old.lines != shown[i].lines.size() or old.last != is_last:
			old = {"row": shown[i], "lines": shown[i].lines.size(), "last": is_last, "box": _row(shown[i], is_last)}
		_boxes.append(old)
	var keep := _boxes.map(func(one: Dictionary) -> Control: return one.box)
	for child in _happened.get_children():
		if not child in keep:
			_happened.remove_child(child)
			child.queue_free()
	for i in keep.size():
		if keep[i].get_parent() == null:
			_happened.add_child(keep[i])
			_happened.move_child(keep[i], i)
	if _rows.size() > MOST_ROWS:
		var earlier: Control = parts.padded(look.label(_say("earlier", {"count": _rows.size() - MOST_ROWS}), 13, look.FAINT), 8, 4)
		_happened.add_child(earlier)
		_happened.move_child(earlier, 0)
	if _rows.is_empty():
		_happened.add_child(parts.padded(look.paragraph(_say("nothing_yet"), 3, 13, look.FAINT), 8, 4))
	_to_last.call_deferred()


func _to_last() -> void:
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _row(row: Dictionary, is_last: bool) -> Control:
	var box := PanelContainer.new()
	var usual: StyleBoxFlat = look.box(Color(look.ACCENT, 0.1) if is_last else Color.TRANSPARENT, 8, 6)
	if is_last:
		usual.set_border_width_all(1)
		usual.border_color = Color(look.ACCENT, 0.7)
	box.add_theme_stylebox_override("panel", usual)
	var inside: HBoxContainer = look.row(8)
	box.add_child(inside)
	var clock: Label = look.label(look.clock(row.t), 13, look.FAINT)
	clock.custom_minimum_size.x = 40
	clock.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	inside.add_child(clock)
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.add_child(words)
	if row.title != "":
		words.add_child(_words(row.title, look.SOFT if row.has("you") else look.INK, 480 if row.has("you") else 640))
	for text in row.lines.slice(0, 30):
		words.add_child(_words(text, look.INK if row.has("end") else look.SOFT, 640 if row.has("end") else 450))
	for goal in row.get("still_open", []).slice(0, 3):
		words.add_child(_words(_say("left_open", {"goal": mission.title("goals." + goal)}), look.WARN, 450))
		if _at_the_end(row) >= 0:
			words.add_child(parts.button(_say("finish_goal"), _finish_goal.bind(row, goal)))
	if row.has("asked"):
		words.add_child(parts.button(_say("ask_again"), ask_again.bind(row.asked, row.t)))
	if row.has("you"):
		var away: Button = parts.button("", forget.bind(row.you), "cross", _say("forget"))
		away.custom_minimum_size = Vector2(26, 24)
		away.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		inside.add_child(away)
	elif row.has("id"):
		box.tooltip_text = _say("open_trigger")
		box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		box.gui_input.connect(_open_on_click.bind(row.id))
	return box


func _words(text: String, colour: Color, weight: int) -> Label:
	var made: Label = look.paragraph(text, 6, 14, colour, weight)
	made.custom_minimum_size.x = 200
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


func _open_on_click(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		window.leave_dry_run.call_deferred(id)


func _fill_question() -> void:
	parts.clear(_ask_box)
	if _question.is_empty():
		return
	var box: VBoxContainer = look.column(6)
	_ask_box.add_child(parts.padded(box, 16, 14, 16, 4))
	box.add_child(look.heading(_say("question"), look.ACCENT))
	box.add_child(_words(_question.ask, look.INK, 620))
	for i in _question.choices.size():
		var b: Button = parts.button(look.plain(_question.choices[i], 60), answer.bind(i + 1))
		b.clip_text = true
		box.add_child(b)
	box.add_child(parts.button(_say("no_answer"), answer.bind(0)))


## A button for everything that a player could call for now. They stay while one is held down, or the click would be lost.
func _fill_calls() -> void:
	if is_working() or window._is_pressing():
		return
	var now: Array = [] if _ended else run.calls()
	if now == _calls:
		return
	_calls = now
	parts.clear(_call_box)
	if now.is_empty():
		return
	var box: VBoxContainer = look.column(6)
	_call_box.add_child(parts.padded(box, 16, 14, 16, 4))
	box.add_child(look.heading(_say("can_call"), look.SOFT))
	for c in now:
		var b: Button = parts.button(look.plain(c.text, 60), let.bind({"call": c.event}), "", _say("call_tip", {"what": mission.title("events." + c.event)}))
		b.clip_text = true
		box.add_child(b)


## The triggers that haven't run, and what each of them waits for.
func _fill_waiting() -> void:
	parts.clear(_still)
	_waiting_known = run.t
	_still_head.text = _say("waiting" if _shows.is_empty() else "shows").to_upper()
	_below.custom_minimum_size.y = LOW
	if not _shows.is_empty():
		_fill_review()
		_fit_review.call_deferred()
		return
	var left := 0
	for id in mission.ids("triggers"):
		var n: String = mission.name_of(id)
		if _rows.any(func(row: Dictionary) -> bool: return row.get("id") == id) or not run.s.get("events", {}).has(n):
			continue
		left += 1
		if left > MOST_WAITING:
			continue
		var one: VBoxContainer = look.column(1)
		one.mouse_filter = Control.MOUSE_FILTER_STOP
		one.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		one.tooltip_text = _say("open_trigger")
		one.gui_input.connect(_open_on_click.bind(id))
		one.add_child(_words(mission.title(id), look.INK, 640))
		for text in missing(n):
			one.add_child(_words(text, look.SOFT, 450))
		_still.add_child(one)
	if left > MOST_WAITING:
		_still.add_child(look.label(look.say("map.list.more", {"count": left - MOST_WAITING}), 13, look.FAINT))
	elif left == 0:
		_still.add_child(look.paragraph(_say("all_ran"), 2, 13, look.FAINT))


## What keeps a trigger from running, in words.
func missing(n: String) -> Array:
	return why_in_words(run.engine.why_not(n))


## What the story engine says about a trigger that hasn't run, in the maker's words. `is_over` after a battle: then it says what it
## waited for, and only numbers that the maker wrote are compared.
func why_in_words(w: Dictionary, is_over := false) -> Array:
	if w.is_empty():
		return []
	if w.why != "":
		return [window.named(w.why)]
	var out := []
	for c in w.conditions:
		if c.met or out.size() >= (4 if not is_over else 12):
			continue
		var said: String = window.tell.plain(window.tell.condition(c.condition, "", c["not"]))
		var text := _as_sentence(window.tell.alone(said))
		if is_over:
			text = look.say("map.last.waited", {"what": said if c.condition.has("after") or window.tell.alone("") != "" else text})
		var counts: bool = not is_over or ["after", "at_least", "at_most", "half"].any(func(key: String) -> bool: return c.condition.has(key))
		if counts and c.has("have") and not c.have is Dictionary and not c.have is Array and not c.have is bool:
			text += ". " + _say("was" if is_over else "now", {"have": look.clock(c.have) if c.condition.has("after") or c.condition.has("ran_out") and (c.have is float or c.have is int) else _holder(c.have) if c.condition.has("vacant") or c.condition.has("held") else mission.shown("", str(int(c.have)) if c.have is float and c.have == floorf(c.have) else c.have)})
		out.append(text)
	if out.is_empty() and w.has("held_needs"):
		out.append(_say("held", {"now": look.clock(w.held), "needs": look.clock(w.held_needs)}))
	return out


func _fill_foot() -> void:
	parts.clear(_foot)
	var wrong: Array = []
	if _ended and plan.has("expect"):
		wrong = run._compare(run.engine.report(), plan.expect)
	var keep: Button = parts.button(_say("keep") if test == "" else _say("keep_as_it_is"), save_test, "", _say("keep_tip"))
	_foot.add_child(keep)
	if run.t > 1.0 and not run.engine.ended():
		var here: Button = parts.button(_say("play_here"), play_here, "play", _say("play_here_tip"))
		if run.above != null and run.above.was_used():        # the battle would know neither who came nor what was paid
			here.disabled = true
			here.tooltip_text = _say("play_here_above")
		_foot.add_child(here)
	var after: Dictionary = window.missions.next_after(run.engine.report()) if _ended and run.engine.ended() else {}
	if not after.is_empty():
		_foot.add_child(parts.button(look.say("map.campaign.go_on", {"what": after.title}), func() -> void:
			window.leave_dry_run()
			window.missions.go_on(after, window.dry_run), "right"))
	if not window.tests.plans.is_empty():
		var all: Button = parts.button(_say("tests", {"count": window.tests.plans.size()}), Callable())
		all.pressed.connect(func() -> void: _offer_tests(all.get_global_rect()))
		_foot.add_child(all)
	if test != "":
		_foot.add_child(parts.button("", _drop_test, "trash", _say("drop_test")))
	var picks: Array = mission.choices_and_level()
	if not picks.is_empty():
		var b: Button = parts.button(_say("picks"), Callable(), "", _say("picks_tip"))
		b.pressed.connect(func() -> void: _offer_picks(b.get_global_rect(), picks))
		_foot.add_child(b)
	var text := _say("keep_about")
	var colour: Color = look.FAINT
	if is_working():
		text = _say("working")
	elif test != "" and _ended:
		text = _say("test_good", {"name": mission.readable(test)}) if wrong.is_empty() else _say("test_bad", {"name": mission.readable(test), "why": window.tests.in_words(wrong)})
		colour = look.GOOD if wrong.is_empty() else look.WARN
	elif test != "":
		text = _say("test_open", {"name": mission.readable(test)})
	elif _ended and _outcome != "":
		text = _outcome
		colour = look.GOOD if run.engine.ended() and _is_won and not _warns else look.WARN
	elif _ended:
		text = _say("over") if run.engine.ended() else _say("time_up")
	_note = look.paragraph(text, 2, 13, colour)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_note.custom_minimum_size.x = 160
	_note.tooltip_text = look.plain(text, 400)
	_foot.add_child(_note)
	# Everybody forgets the minutes that players read in the list, and here somebody has just counted them.
	var took := ceili(run.t / 60.0)
	if _ended and _by_itself != null and run.engine.ended() and run.engine.report().result == "won" and not window.last_try.is_about_right(took):
		_foot.add_child(parts.button(look.say("map.last.minutes", {"minutes": took}), window.last_try.take_minutes.bind(took), "", look.say("map.last.minutes_tip", {"minutes": int(window.last_try._said_minutes())})))
	var travel: LineEdit = parts.field("" if plan.travel == "distance" else plan.travel, _set_travel, _say("by_distance"), 6)
	travel.custom_minimum_size.x = 110
	travel.size_flags_horizontal = Control.SIZE_SHRINK_END
	var pair: Control = parts.pair(_say("travel"), travel)
	pair.custom_minimum_size.x = 250
	pair.tooltip_text = _say("travel_tip")
	_foot.add_child(pair)


## The battle begins with this moment instead of the briefing. What the maker let happen until now has happened there, too.
func play_here() -> void:
	play(false)
	if is_working() or run == null or run.engine.ended():
		return
	window.play_it(str(plan.chosen.get("difficulty", "normal")), {"from": run.moment(), "chosen": plan.chosen.duplicate()})


# Who has a post, by name.
func _holder(who: Variant) -> String:
	return mission.title("people." + str(who)) if mission.entry("people." + str(who)) != null else _say("post_empty")


func _set_travel(text: String) -> void:
	if text.strip_edges() == "":
		plan["travel"] = "distance"
		_begin(run.t)
		_drawn = []
		return
	var time: Variant = window.blank._read("time", text)
	if time is String and time.contains(":"):
		plan["travel"] = "%d:%02d" % [mini(int(_seconds(time)), 3599) / 60, mini(int(_seconds(time)), 3599) % 60]
		_begin(run.t)
	else:
		window.toast(look.say("map.blank.not_time"))
	_drawn = []


func _offer_picks(near: Rect2, picks: Array) -> void:
	var all := []
	for one in picks:
		for word in one.of:
			var usual: Variant = "normal" if one.value == "difficulty" else mission.value_of(one.value).get("start")
			var ticked: bool = window.parts.same(plan.chosen.get(one.value, usual), word)
			all.append([[one.value, str(word)], mission._called(one.of[word], str(word)), _say("picked") if ticked else "", one.name])
	_choose(near, all, func(pick: Array) -> void:
		plan.chosen[pick[0]] = pick[1]
		_begin(run.t))


# --- Saved tests ---------------------------------------------------------------------------------

## What went on until now is how it shall go: the plan with what came of it.
func as_test() -> Dictionary:
	var report: Dictionary = run.engine.report()
	var made := plan.duplicate(true)
	made["minutes"] = ceilf(run.t / 6.0) / 10.0 if not report.ended else ceilf(run.t / 60.0) + 1.0
	made.then = made.then.filter(func(x: Dictionary) -> bool: return _seconds(x.at) <= run.t)
	var expect := {}
	if report.ended:
		expect["ending"] = report.ending
	expect["ran"] = report.events.keys().filter(func(n: String) -> bool: return report.events[n] > 0)
	expect["never"] = report.never_ran
	for state in ["done", "failed"]:
		expect[state] = report.goals.keys().filter(func(n: String) -> bool: return report.goals[n] == state)
	expect["achieved"] = report.achieved
	for key in expect.keys():
		if expect[key] is Array and expect[key].is_empty():
			expect.erase(key)
	made["expect"] = expect
	for key in ["answers", "chosen", "seats"]:
		if made.get(key) is Dictionary and made[key].is_empty():
			made.erase(key)
	return made


func save_test() -> void:
	play(false)
	if test != "":
		_keep_as(test)
		return
	window.ask_for_text(_say("name_it"), _say("usual_name", {"number": window.tests.plans.size() + 1}), look.say("map.top.save"), func(text: String) -> void:
		var called: String = window.scripts.mission_details.short_name(text).left(48)
		if called == "":
			called = "test"
		var free := called
		var i := 2
		while not window.tests.is_free(free):
			free = "%s_%d" % [called, i]
			i += 1
		_keep_as(free))


func _keep_as(called: String) -> void:
	plan = {"travel": "0:30", "seed": 1, "then": [], "answers": {}, "chosen": {}}.merged(as_test(), true)
	test = called
	window.tests.keep(called, as_test())
	window.tests_changed()
	window.toast(_say("kept" if window.files.is_mine() else "kept_later", {"name": mission.readable(called)}))
	_drawn = []
	_fill()


func _offer_tests(near: Rect2) -> void:
	var all := []
	for n in window.tests.plans:
		var wrong: Variant = window.tests.results.get(n)
		all.append([n, mission.readable(n), _say("result_none") if wrong == null else (_say("result_good") if wrong.is_empty() else _say("result_bad"))])
	_choose(near, all, look_at_test)


## Opens a saved test and plays it to its end.
func look_at_test(called: String) -> void:
	if window.tests.plans.has(called) and open(window.tests.plans[called], called):
		_goal = INF


func _drop_test() -> void:
	var called := test
	window.ask_people(_say("drop_title", {"name": mission.readable(called)}), _say("drop_text"), [[_say("drop_test"), func() -> void:
		window.tests.drop(called)
		test = ""
		plan.erase("expect")
		window.tests_changed()
		_drawn = []
		_fill()], [look.say("map.pick.cancel"), Callable()]], true)
