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
var _because := {}                 # name of a goal that failed, or "" for the whole battle -> [why, what a click leads to]
var _fell := {}                    # name of a group of the players -> [men left, men at the start]
var _lost := false
var _won := false
var _hidden := false


func forget() -> void:
	_said = ""
	_silent = []
	_waited = {}
	_goals = {}
	_because = {}
	_fell = {}
	_lost = false
	_won = false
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
	_fell = how.get("fell", {}).duplicate(true)
	_lost = how.get("ended", false) and not how.get("won", false)
	_won = how.get("ended", false) and how.get("won", false)
	_find_reasons(log, how.get("there", {}))
	# What went as it should says nothing here. What the engine has to say about it is a whole sentence.
	_log = log.filter(func(one: Variant) -> bool: return one is Dictionary and not one.get("did", false) and (one.has("run") or one.step == "goal" or str(one.text).ends_with(".") or str(one.text).contains(" couldn't do this")))
	for one in _log:
		if one.has("run"):
			if not _runs.has(one.event):
				_runs[one.event] = []
			_runs[one.event].append(one.t)


# What made each goal fail, and what ended a battle that no goal decided. The engine notes the step that did it just before.
func _find_reasons(log: Array, there: Dictionary) -> void:
	for i in log.size():
		var one: Variant = log[i]
		if not one is Dictionary:
			continue
		if one.step == "goal" and one.text.ends_with(" is failed"):
			var goal: String = one.text.get_slice("\"", 1)
			var g: Variant = mission.entry("goals." + goal)
			if not g is Dictionary:
				continue
			var by := _step_before(log, i, "fail", one.t)
			var at := {"at": look.clock(one.t)}
			if by != "":
				_because[goal] = [say("because.trigger", at.merged({"what": mission.title("events." + by)})), "events." + by]
			elif g.get("do") == "hold" and g.get("place") is String:
				var who: Array = there.get(goal, []).filter(func(n: Variant) -> bool: return mission.entry("groups." + str(n)) != null)
				var names: String = ", ".join(who.slice(0, 3).map(func(n: Variant) -> String: return mission.title("groups." + str(n))))
				_because[goal] = [say("because.alone_who" if not who.is_empty() else "because.alone", at.merged({"where": mission.title("places." + g.place), "who": names})), "groups." + str(who[0]) if not who.is_empty() else "places." + str(g.place)]
			elif g.get("do") == "keep_alive":
				var id: String = "people." + str(g.person) if g.get("person") is String else "groups." + str(g.get("group"))
				_because[goal] = [say("because.dead", at.merged({"who": mission.title(id)})), id]
			else:
				_because[goal] = [say("because.time", at), "goals." + goal]
		elif one.step == "end" and one.event == "" and _lost:
			var by := _step_before(log, i, "end", one.t)
			if by != "":
				_because[""] = [say("because.trigger_ends", {"what": mission.title("events." + by)}), "events." + by]
		elif one.event == "" and one.step == "" and _lost and str(one.text).contains(" anyone left to lead, "):
			_because[""] = [say("because.nobody"), ""]


# The trigger whose step of this kind came at the same moment, the last one before entry `i`.
static func _step_before(log: Array, i: int, word: String, at: float) -> String:
	for k in range(i - 1, maxi(-1, i - 40), -1):
		var one: Variant = log[k]
		if one is Dictionary and one.t < at - 0.3:
			break
		if one is Dictionary and one.step == word and one.event != "":
			return one.event
	return ""


func is_there() -> bool:
	return _said != ""


## A trigger has another name now.
func renamed(part: String, from: String, to: String) -> void:
	for all in [_because if part == "goals" else {}, _fell if part == "groups" else {}]:
		if all.has(from):
			all[to] = all[from]
			all.erase(from)
	for one in _because.values():
		if one[1] == "%s.%s" % [part, from]:
			one[1] = "%s.%s" % [part, to]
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
	return is_there() and mission.part_of(id) == "events" and not _runs.has(mission.name_of(id)) and not _is_for_defeat(mission.name_of(id))


## Whoever lost or left hasn't seen the rest, so there it is nothing to worry about that something didn't run.
func was_won() -> bool:
	return _won


## Those that never ran and may be meant to run, by name.
func silent() -> Array:
	return _silent.filter(func(n: Variant) -> bool: return mission.entry("events." + str(n)) != null and not _is_for_defeat(str(n)))


# After a victory nobody misses a trigger that only says how it is lost.
func _is_for_defeat(name: String) -> bool:
	var e: Variant = mission.entry("events." + name)
	if not _won or not e is Dictionary or not e.get("do") is Array or e.do.is_empty():
		return false
	var fails := func(step: Variant) -> bool: return step is Dictionary and (step.has("fail") or mission.same_text(step.get("end"), "lost") or step.get("end") is String and mission.same_text(_table(mission.entry("endings." + step.end)).get("result"), "lost"))
	return e.do.any(fails) and e.do.all(func(step: Variant) -> bool: return fails.call(step) or step is Dictionary and (step.has("talk") or step.has("say") or step.has("wait")))


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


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
	if _because.has(""):
		_reason(all, _because[""])
	for name in _goals.keys().filter(func(n: Variant) -> bool: return mission.entry("goals." + str(n)) != null).slice(0, GOALS):
		_goal(all, str(name))
		if _because.has(str(name)):
			_reason(all, _because[str(name)])
	_losses(all)
	# What the story couldn't do is a mistake. A trigger that never ran may be meant so.
	var bad: Array = lines().filter(func(one: Dictionary) -> bool: return one.bad and one.id != "" and mission.entry(one.id) != null)
	if not bad.is_empty():
		all.add_child(look.label(say("couldnt"), 13, look.WARN))
		for one in bad.slice(0, 2):
			all.add_child(_link(one.text, one.id))
	var never: Array = silent()
	if not never.is_empty():
		# In a battle that was lost or left most of them belong to what would have come later. Why each one waited is said once it is chosen.
		all.add_child(look.label(say("silent" if _won else "silent_lost" if _lost else "silent_left"), 13, look.WARN if _won else look.FAINT))
		for n in never.slice(0, SILENT):
			all.add_child(_link(mission.title("events." + str(n)), "events." + str(n)))
			if not _lost:
				_reasons(all, str(n), 2)
		if never.size() > SILENT:
			all.add_child(look.paragraph(say("more", {"count": never.size() - SILENT}), 2, 13, look.FAINT))
	elif bad.is_empty():
		all.add_child(look.paragraph(say("all_fine" if _silent.is_empty() else "all_fine_won"), 5, 13, look.SOFT))
	if _minutes > 0 and not is_about_right(_minutes):
		all.add_child(parts.button(say("minutes", {"minutes": _minutes}), take_minutes.bind(_minutes), "", say("minutes_tip", {"minutes": int(_said_minutes())})))
	all.add_child(parts.button(say("open"), open, "", say("open_tip")))
	_end(all)


# Why it failed. A click leads to whom or what it was.
func _reason(all: VBoxContainer, why_: Array) -> void:
	if why_[1] == "" or mission.entry(why_[1]) == null:
		all.add_child(look.paragraph(why_[0], 4, 13, look.WARN))
		return
	var row := MarginContainer.new()
	row.add_theme_constant_override("margin_left", look.px(26))
	var text: Label = look.paragraph(why_[0], 4, 13, look.WARN)
	text.mouse_filter = Control.MOUSE_FILTER_STOP
	text.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	text.tooltip_text = say("because.tip", {"what": mission.title(why_[1])})
	text.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			window.choose_thing.call_deferred(why_[1]))
	row.add_child(text)
	all.add_child(row)


# What it cost: in a won battle that says how hard it was, in a lost one who was gone first.
func _losses(all: VBoxContainer) -> void:
	var some: Array = _fell.keys().filter(func(n: Variant) -> bool: return mission.entry("groups." + str(n)) != null)
	var men := 0
	var left := 0
	for n in some:
		men += int(_fell[n][1])
		left += int(_fell[n][0])
	if men <= 0:
		return
	var gone: Array = some.filter(func(n: Variant) -> bool: return int(_fell[n][0]) == 0 and int(_fell[n][1]) > 0).map(func(n: Variant) -> String: return mission.title("groups." + str(n)))
	var text: String = say("losses", {"fell": men - left, "men": men}) if left < men else say("no_losses", {"men": men})
	if not gone.is_empty():
		text += " " + say("nobody_left_of", {"who": ", ".join(gone.slice(0, 4)) + ("…" if gone.size() > 4 else "")})
	all.add_child(look.paragraph(text, 4, 13, look.SOFT))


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
