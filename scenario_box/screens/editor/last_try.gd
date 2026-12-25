extends RefCounted
## What the last battle from the editor showed: which trigger ran when, and what the story couldn't do. Only read, and only kept
## until another mission is opened.

const MOST := 300                  # lines in the list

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


func forget() -> void:
	_said = ""
	_log = []
	_runs = {}


## `text` says how the battle ended.
func take(log: Array, text: String) -> void:
	forget()
	_said = text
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
	if part != "events":
		return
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
