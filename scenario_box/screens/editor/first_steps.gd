extends RefCounted
## What comes next in a new mission: a short list on the right, with a button for the next step. It is worked out from the
## scenario each time and never kept in it. It goes once the mission was tried, or when the maker hides it.

const STEPS := ["map", "ours", "theirs", "goal", "trigger", "play"]
## Without these nothing can be played.
const NEEDED := ["map", "ours", "theirs", "goal"]

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var desk: RefCounted:
	get: return window.desk
var mission: RefCounted:
	get: return window.mission

var hidden := false
## The file that remembers it.
var _file := ""
# Only a mission that was begun with something missing gets the list, so that finished ones aren't lectured.
var _is_new := false


func setup() -> void:
	_file = window.files.kept.get_base_dir().path_join("editor.json")
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file)) if FileAccess.file_exists(_file) else null
	hidden = kept is Dictionary and kept.get("first_steps") is bool and not kept.first_steps


func begin() -> void:
	_is_new = false


func hide(on: bool) -> void:
	hidden = on
	_is_new = true
	window.played = false
	window.files.writer.save(_file, {"first_steps": not on})
	window._details.fill.call_deferred()


func is_wanted() -> bool:
	if hidden or window.played or window.guided.on:
		return false
	_is_new = _is_new or NEEDED.any(func(step: String) -> bool: return not is_done(step))
	return _is_new


func is_done(step: String) -> bool:
	match step:
		"map":
			var map: Variant = desk.edits.scenario.get("map")
			return map is Dictionary and str(map.get("code", "")) != ""
		"ours":
			return _groups().any(func(e: Dictionary) -> bool: return mission.leader(e) == "player")
		"theirs":
			return not _enemies().is_empty()
		"goal":
			var goals: Dictionary = mission.all_of("goals")
			return goals.values().any(func(g: Variant) -> bool: return g is Dictionary and not mission._yes(g.get("optional"))) or _ends(mission.all_of("events"), 0)
		"trigger":
			return not mission.all_of("events").is_empty()
	return window.played


## The first step that isn't done.
func next() -> String:
	for step in STEPS:
		if not is_done(step):
			return step
	return "play"


## The whole list, or one line while something is chosen.
func fill(all: VBoxContainer) -> void:
	if not is_wanted():
		return
	var now := next()
	if not desk.chosen.is_empty():
		all.add_child(look.label(_say("next.short", {"what": _say("next." + now)}), 13, look.ACCENT))
		all.add_child(_button(now, false))
	else:
		all.add_child(look.heading(_say("next.title")))
		for step in STEPS:
			_row(all, step, step == now)
		all.add_child(parts.button(_say("next.hide"), hide.bind(true)))
	all.add_child(look.gap(2))
	all.add_child(look.rule())
	all.add_child(look.gap(2))


func do_it(step: String) -> void:
	match step:
		"map":
			window.open_picker()
		"ours", "theirs":
			window.set_work("mission")
			var side := _side(step == "ours")
			if side == "":
				return desk.tell(_say("next.no_side"))
			desk.side = side
			desk.take_tool("groups", "rifles")
			desk.choose([])
			window.refresh_all()
			desk.tell(_say("next.place_" + step))
		"goal":
			window.set_work("mission")
			window.new_entry("goals")
			var made: Variant = mission.entry(desk.chosen[0]) if desk.chosen.size() == 1 else null
			# A goal that can be reached at once. What it is can be changed right there.
			if made is Dictionary and not _enemies().is_empty():
				var enemy: String = _enemies()[0]
				mission.change(desk.chosen[0], {"do": "destroy", "group": mission.name_of(enemy), "text": _say("next.goal_name", {"who": mission.title(enemy)})})
		"trigger":
			window.set_work("mission")
			window.new_entry("triggers")
		"play":
			window.play_it()


func _row(all: VBoxContainer, step: String, is_next: bool) -> void:
	var done := is_done(step)
	var row: HBoxContainer = look.row(10)
	var sign: Control = parts.Sign.new()
	sign.kind = "good" if done else "open"
	sign.colour = look.GOOD if done else (look.ACCENT if is_next else look.FAINT)
	sign.custom_minimum_size = Vector2(18, 18)
	sign.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(sign)
	var text: VBoxContainer = look.column(3)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(look.paragraph(_say("next." + step), 2, 14, look.INK if is_next else look.SOFT, 600 if is_next else 400))
	if is_next:
		text.add_child(look.paragraph(_say("next.about_" + step), 4, 13, look.FAINT))
	row.add_child(text)
	all.add_child(row)
	if is_next:
		all.add_child(_button(step, true))


func _button(step: String, gold: bool) -> Button:
	var text := _say("next.do_" + step)
	return parts.main_button(text, do_it.bind(step)) if gold else parts.button(text, do_it.bind(step))


func _groups() -> Array:
	return mission.all_of("groups").values().filter(func(e: Variant) -> bool: return e is Dictionary)


# The ids of groups on a side that no player leads, or against another player on the second side.
func _enemies() -> Array:
	var ours := _side(true)
	return mission.ids("groups").filter(func(id: String) -> bool:
		var e: Variant = mission.entry(id)
		return e is Dictionary and str(e.get("side", "")) != ours)


func _side(ours: bool) -> String:
	var led: Array = mission.led_by_players()
	var first: String = str(led[0]) if not led.is_empty() else ""
	if ours:
		return first
	for n in mission.all_of("sides"):
		if str(n) != first:
			return str(n)
	return ""


# Is there a step that ends the mission?
func _ends(what: Variant, deep: int) -> bool:
	if deep > 12:
		return false
	if what is Dictionary:
		return what.has("end") or what.values().any(func(v: Variant) -> bool: return _ends(v, deep + 1))
	return what is Array and what.any(func(v: Variant) -> bool: return _ends(v, deep + 1))


func _say(key: String, values := {}) -> String:
	return look.say("map." + key, values)
