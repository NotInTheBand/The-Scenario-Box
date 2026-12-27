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
			return mission.ids("goals").any(func(id: String) -> bool: return _counts(id) and can_be_reached(id)) or _uses(mission.all_of("events"), "end")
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
		# "Play it" is at the top already.
		if now == "play":
			return
		var short: Button = parts.button(_say("next.short", {"what": _say("next." + now)}), do_it.bind(now), "right", _say("next.do_" + now))
		parts.tint(short, look.ACCENT)
		parts.ink(short, look.ACCENT)
		short.add_theme_font_size_override("font_size", 13)
		short.custom_minimum_size.y = 28
		all.add_child(short)
	else:
		all.add_child(look.heading(_say("next.title")))
		if now == "play":
			# All is done, and the button for it is at the top. So one line instead of five ticks and the same button again.
			var row: HBoxContainer = look.row(10)
			_said_ready = can_be_played()
			row.add_child(_sign("good", look.GOOD) if _said_ready else _sign("warn", look.THEIRS))
			var text: VBoxContainer = look.column(3)
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			text.add_child(look.paragraph(_say("next.ready" if _said_ready else "next.not_ready"), 2, 14, look.INK, 600))
			text.add_child(look.paragraph(_say("next.about_ready" if _said_ready else "next.about_not_ready"), 4, 13, look.FAINT))
			row.add_child(text)
			all.add_child(row)
		else:
			for step in STEPS:
				_row(all, step, step == now)
		all.add_child(parts.button(_say("next.hide"), hide.bind(true)))
	all.add_child(look.gap(2))
	all.add_child(look.rule())
	all.add_child(look.gap(2))


## Nothing that was found keeps the mission from being played.
func can_be_played() -> bool:
	return window._map_errors <= 0 and window._mission_errors <= 0


var _said_ready := true

## The check has found something else than what the list says.
func is_behind() -> bool:
	return desk.chosen.is_empty() and is_wanted() and next() == "play" and _said_ready != can_be_played()


func do_it(step: String) -> void:
	match step:
		"map":
			window.open_picker()
		"ours", "theirs":
			window.set_work("mission")
			var side := _side(step == "ours")
			if side == "":
				desk.choose([])          # then the sides and who leads them are on the right
				return desk.tell(_say("next.no_side" if step == "theirs" else "next.nobody_leads"))
			desk.side = side
			desk.take_tool("groups", "rifles")
			desk.choose([])
			window.refresh_all()
			desk.tell(_say("next.place_" + step))
		"goal":
			window.set_work("mission")
			# One that is there already but can't be reached comes first, or it would keep the mission from ever being won.
			var open: Array = mission.ids("goals").filter(func(id: String) -> bool: return _counts(id) and not can_be_reached(id))
			if open.is_empty():
				window.new_entry("goals")
			else:
				window.choose_thing(open[0])
			var made: Variant = mission.entry(desk.chosen[0]) if desk.chosen.size() == 1 else null
			# A goal that can be reached at once. What it is can be changed right there. What the maker chose themselves stays, and
			# they fill in what it still needs.
			if made is Dictionary and made.get("do", "story") in ["story", "destroy"] and not _enemies().is_empty():
				var enemy: String = _enemies()[0]
				var fields := {"do": "destroy", "group": mission.name_of(enemy)}
				if str(made.get("text", "")) in ["", _say("new.goal_name"), window.quick.text_for(made)]:
					fields["text"] = window.quick.text_for(fields)
				mission.change(desk.chosen[0], fields)
			elif not open.is_empty():
				desk.tell(_say("next.fill_goal"))
		"trigger":
			window.set_work("mission")
			window.new_entry("triggers")
		"play":
			window.play_it()


func _row(all: VBoxContainer, step: String, is_next: bool) -> void:
	var done := is_done(step)
	var row: HBoxContainer = look.row(10)
	row.add_child(_sign("good" if done else "open", look.GOOD if done else (look.ACCENT if is_next else look.FAINT)))
	var text: VBoxContainer = look.column(3)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(look.paragraph(_say("next." + step), 2, 14, look.INK if is_next else look.SOFT, 600 if is_next else 400))
	if is_next:
		text.add_child(look.paragraph(_say("next.about_" + step), 4, 13, look.FAINT))
	row.add_child(text)
	all.add_child(row)
	if is_next:
		all.add_child(_button(step, true))


func _sign(kind: String, colour: Color) -> Control:
	var sign: Control = parts.Sign.new()
	sign.kind = kind
	sign.colour = colour
	sign.custom_minimum_size = Vector2(18, 18)
	sign.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return sign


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


func _counts(id: String) -> bool:
	var goal: Variant = mission.entry(id)
	return goal is Dictionary and not mission._yes(goal.get("optional"))


## Is everything filled in that this goal needs, and does it still exist? One that triggers decide needs a trigger that does.
func can_be_reached(id: String) -> bool:
	var goal: Dictionary = mission.entry(id)
	var kind := str(goal.get("do", ""))
	if kind == "story":
		return [mission.all_of("events"), mission.all_of("own_steps")].any(func(all: Dictionary) -> bool: return _uses(all, "finish", mission.name_of(id)))
	var about: Dictionary = mission.words.goals.get(kind, {})
	if about.has("one_of"):
		return about.one_of.any(func(f: String) -> bool: return goal.get(f) != null)
	var needs: Dictionary = about.get("with", {})
	return needs.keys().all(func(f: String) -> bool:
		var value: Variant = goal.get(f)
		match str(needs[f]):
			"place": return mission.all_of("places").has(value)
			"group_or_side": return ["groups", "sides", "lists"].any(func(part: String) -> bool: return mission.all_of(part).has(value))
		return value != null)


# Is there a step with this word in there, about `whom` if that is given?
func _uses(what: Variant, word: String, whom := "", deep := 0) -> bool:
	if deep > 12:
		return false
	if what is Dictionary:
		if what.has(word) and (whom == "" or str(what[word]) == whom):
			return true
		what = what.values()
	return what is Array and what.any(func(v: Variant) -> bool: return _uses(v, word, whom, deep + 1))


func _say(key: String, values := {}) -> String:
	return look.say("map." + key, values)
