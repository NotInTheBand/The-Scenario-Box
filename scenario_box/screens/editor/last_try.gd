extends RefCounted
## What the last battle from the editor showed: which trigger ran when, and what the story couldn't do. Only read, and only kept
## until another mission is opened.

const MOST := 300                  # lines in the list
const SILENT := 4                  # triggers that never ran, on the right
const GOALS := 6

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var mission: RefCounted:
	get: return window.mission

var _said := ""                    # how it ended
var _log := []                     # the story engine's own: {"t", "event", "step", "text"}, with "run" where a trigger ran
var _runs := {}                    # name of a trigger -> the times at which it ran


func say(key: String, with := {}) -> String:
	return look.say("map.last." + key, with)


var _silent := []                  # names of the triggers that never ran
var _waited := {}                  # name of such a trigger -> what the story engine says it waited for
var _goals := {}                   # name of a goal -> its state at the end
var _hidden := false


func forget() -> void:
	_said = ""
	_silent = []
	_waited = {}
	_goals = {}
	_minutes = 0
	_hidden = false
	_log = []
	_runs = {}


## `text` says how the battle ended.
func take(log: Array, text: String, how := {}) -> void:
	forget()
	_said = text
	_silent = how.get("never_ran", []).duplicate()
	_waited = how.get("waited", {}).duplicate(true)
	_goals = how.get("goals", {}).duplicate()
	_minutes = ceili(how.get("seconds", 0.0) / 60.0) if how.get("won", false) else 0
	# What went as it should says nothing here. What the engine has to say about it is a whole sentence.
	_log = log.filter(func(one: Variant) -> bool: return one is Dictionary and not one.get("did", false) and (one.has("run") or one.step == "goal" or str(one.text).ends_with(".") or str(one.text).contains(" couldn't do this")))
	for one in _log:
		if one.has("run"):
			if not _runs.has(one.event):
				_runs[one.event] = []
			_runs[one.event].append(one.t)


func is_there() -> bool:
	return _said != ""


## A trigger has another name now.
func renamed(part: String, from: String, to: String) -> void:
	if part == "goals" and _goals.has(from):
		_goals[to] = _goals[from]
		_goals.erase(from)
	if part != "events":
		return
	if from in _silent:
		_silent[_silent.find(from)] = to
	if _waited.has(from):
		_waited[to] = _waited[from]
		_waited.erase(from)
	if _runs.has(from):
		_runs[to] = _runs[from]
		_runs.erase(from)
	for one in _log:
		if one.event == from:
			one["event"] = to


## "ran at 0:12", for the list of triggers. "" without a battle, or for something that is no trigger.
func of(id: String) -> String:
	if not is_there() or mission.part_of(id) != "events":
		return ""
	var times: Array = _runs.get(mission.name_of(id), [])
	match times.size():
		0: return say("never")
		1: return say("once", {"at": look.clock(times[0])})
	return say("often", {"count": times.size(), "at": look.clock(times[0])})


func never_ran(id: String) -> bool:
	return is_there() and mission.part_of(id) == "events" and not _runs.has(mission.name_of(id))


## From the first to the last: {"t", "id", "text", "bad"}. `id` leads to something of the mission, or is "".
func lines() -> Array:
	var out := []
	for one in _log:
		var event: String = str(one.event)
		if one.has("run"):
			out.append({"t": one.t, "id": "events." + event, "text": mission.title("events." + event) if one.run == 1 else say("again", {"what": mission.title("events." + event), "count": int(one.run)}), "bad": false})
		elif one.step == "goal":
			var goal: String = one.text.get_slice("\"", 1)
			out.append({"t": one.t, "id": "goals." + goal, "text": say("goal_" + one.text.get_slice("\" is ", 1), {"what": mission.title("goals." + goal)}), "bad": false})
		else:
			var text: String = window._in_our_words(one.text, true)
			out.append({"t": one.t, "id": "events." + event if event != "" else "", "text": "%s: %s" % [mission.title("events." + event), text] if event != "" else text, "bad": event != "" or one.step != ""})
	return out


## Why a trigger never ran, in sentences.
func why(name: String) -> Array:
	var out: Array = window.dry.why_in_words(_waited.get(name, {}), true)
	return out if not out.is_empty() or not _waited.has(name) else [say("just_ready")]


# --- How long it takes ---------------------------------------------------------------------------

var _minutes := 0                  # what the mission took when it was won, 0 if it wasn't

func _said_minutes() -> float:
	var now: Variant = window.desk.edits.scenario.get("minutes")
	return float(now) if now is float or now is int else 20.0


## Whether the time that players read in the list is near enough to this one.
func is_about_right(minutes: int) -> bool:
	return absf(_said_minutes() - minutes) <= maxf(2.0, minutes * 0.4)


func take_minutes(minutes: int) -> void:
	window.desk.edits.set_part(["minutes"], minutes)
	window.refresh_all()


# --- On the right --------------------------------------------------------------------------------

## What the last battle leaves to do, above everything else on the right. While something is chosen only what concerns that.
func fill(all: VBoxContainer) -> void:
	if not is_there() or _hidden or window.desk.work != "mission":
		return
	var chosen: Array = window.desk.chosen
	if not chosen.is_empty():
		var name: String = mission.name_of(chosen[0])
		if chosen.size() > 1 or not chosen[0].begins_with("events.") or not name in _silent or not window.desk.spots.is_empty():
			return
		all.add_child(look.label(say("never_here"), 13, look.WARN))
		_reasons(all, name, 4)
		return _end(all)
	var head: HBoxContainer = look.row(6)
	var title: Label = look.heading(say("yours"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(parts.button("", _hide, "cross", say("hide")))
	all.add_child(head)
	all.add_child(look.paragraph(_said, 5, 14, look.INK))
	for name in _goals.keys().filter(func(n: Variant) -> bool: return mission.entry("goals." + str(n)) != null).slice(0, GOALS):
		_goal(all, str(name))
	# What the story couldn't do is a mistake. A trigger that never ran may be meant so.
	var bad: Array = lines().filter(func(one: Dictionary) -> bool: return one.bad and one.id != "" and mission.entry(one.id) != null)
	if not bad.is_empty():
		all.add_child(look.label(say("couldnt"), 13, look.WARN))
		for one in bad.slice(0, 2):
			all.add_child(_link(one.text, one.id))
	var silent: Array = _silent.filter(func(n: Variant) -> bool: return mission.entry("events." + str(n)) != null)
	if not silent.is_empty():
		all.add_child(look.label(say("silent"), 13, look.WARN))
		for n in silent.slice(0, SILENT):
			all.add_child(_link(mission.title("events." + str(n)), "events." + str(n)))
			_reasons(all, str(n), 2)
		if silent.size() > SILENT:
			all.add_child(look.paragraph(say("more", {"count": silent.size() - SILENT}), 2, 13, look.FAINT))
	elif bad.is_empty():
		all.add_child(look.paragraph(say("all_fine"), 4, 13, look.SOFT))
	if _minutes > 0 and not is_about_right(_minutes):
		all.add_child(parts.button(say("minutes", {"minutes": _minutes}), take_minutes.bind(_minutes), "", say("minutes_tip", {"minutes": int(_said_minutes())})))
	all.add_child(parts.button(say("open"), open, "", say("open_tip")))
	_end(all)


func _end(all: VBoxContainer) -> void:
	all.add_child(look.gap(2))
	all.add_child(look.rule())
	all.add_child(look.gap(2))


func _hide() -> void:
	_hidden = true
	window._details.fill.call_deferred()


func _goal(all: VBoxContainer, name: String) -> void:
	var state: String = str(_goals[name])
	var row: HBoxContainer = look.row(8)
	var sign: Control = parts.Sign.new()
	sign.kind = {"done": "good", "failed": "cross"}.get(state, "open")
	sign.colour = {"done": look.GOOD, "failed": look.WARN}.get(state, look.FAINT)
	sign.custom_minimum_size = Vector2(18, 18)
	sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sign)
	var text: String = mission.title("goals." + name)
	if state != "done":
		text = say("goal_was." + (state if state in ["failed", "waits", "gone"] else "open"), {"what": text})
	row.add_child(_link(text, "goals." + name))
	all.add_child(row)


func _reasons(all: VBoxContainer, name: String, most: int) -> void:
	var some := why(name)
	for text in some.slice(0, most):
		all.add_child(look.paragraph(text, 3, 13, look.SOFT))
	if some.size() > most:
		all.add_child(look.label(say("and_more_one" if some.size() - most == 1 else "and_more", {"count": some.size() - most}), 13, look.FAINT))


func _link(text: String, id: String) -> Button:
	var button: Button = parts.button(text, func() -> void: window.choose_thing(id))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.tooltip_text = look.plain(text, 400)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


# --- The whole list ------------------------------------------------------------------------------

func open() -> void:
	window._drop_sheet()
	window._sheet = window._over()
	var all: VBoxContainer = window._sheet_inside(say("title"), "")
	all.custom_minimum_size.x = minf(760.0, window._root.size.x - 90.0)
	all.add_child(look.paragraph(_said, 4, 14, look.SOFT))
	var list: VBoxContainer = look.column(1)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var some := lines()
	for one in some.slice(0, MOST):
		list.add_child(_line(one))
	if some.is_empty():
		list.add_child(look.paragraph(say("nothing"), 2, 14, look.FAINT))
	elif some.size() > MOST:
		list.add_child(look.label(look.say("map.list.more", {"count": some.size() - MOST}), 13, look.FAINT))
	var scroll: ScrollContainer = parts.scroll(list)
	scroll.custom_minimum_size.y = clampf(some.size() * look.px(32), 60.0, window._root.size.y * 0.55)
	all.add_child(scroll)
	var foot: HBoxContainer = look.row(8)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(parts.main_button(look.say("map.close"), window._drop_sheet))
	all.add_child(foot)


func _line(one: Dictionary) -> Control:
	var row: HBoxContainer = look.row(10)
	var time: Label = look.label(look.clock(one.t), 14, look.FAINT)
	time.custom_minimum_size.x = look.px(56)
	time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(time)
	if one.id == "" or mission.entry(one.id) == null:
		row.add_child(look.paragraph(one.text, 2, 14, look.WARN if one.bad else look.SOFT, 400))
		row.custom_minimum_size.y = look.px(28)
		return row
	var button: Button = parts.button(one.text, func() -> void:
		window._drop_sheet()
		window.choose_thing(one.id))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.tooltip_text = look.plain(one.text, 400)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 6, 2))
	if one.bad:
		button.add_theme_color_override("font_color", look.WARN)
	row.add_child(button)
	return row
