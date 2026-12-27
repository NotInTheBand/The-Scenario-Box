extends RefCounted
## What comes next in a new mission: a short list on the right, with a button for the next step. It is worked out from the
## scenario each time and never kept in it. It goes once the mission was tried, or when the maker hides it.

const STEPS := ["map", "ours", "theirs", "goal", "trigger", "tell", "play"]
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
	window._details.mission_details.settings_open = false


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


## Whether the mission is still being begun, with this list or with the guide: what is missing is a step then and no mistake.
func is_beginning() -> bool:
	return window.guided.on or is_wanted()


func is_done(step: String) -> bool:
	match step:
		"map":
			var map: Variant = desk.edits.scenario.get("map")
			return map is Dictionary and str(map.get("code", "")) != ""
		"ours":
			# Triggers may keep somebody's groups until the battle has begun, and hand them over then.
			return _groups().any(func(e: Dictionary) -> bool: return mission.leader(e) == "player" or e.get("seat") is String) or _uses(mission.all_of("events"), "owner")
		"theirs":
			return not _enemies().is_empty()
		"goal":
			return mission.ids("goals").any(func(id: String) -> bool: return _counts(id) and can_be_reached(id)) or _ends_well()
		"trigger":
			# One that nobody has filled in yet doesn't say anything.
			return mission.all_of("events").values().any(func(e: Variant) -> bool: return e is Dictionary and e.has("when") and e.get("do") is Array and not e.do.is_empty() \
				and not (e.do.size() == 1 and e.do[0] is Dictionary and e.do[0].keys() == ["fail"]))      # the editor puts that one there with a goal
		"tell":
			return mission.briefing().any(func(line: Variant) -> bool: return line is Dictionary and str(line.get("say", "")) != "")
	return window.played


## The first step that isn't done. Before the last one comes whatever still keeps the mission from being played.
func next() -> String:
	for step in STEPS:
		if not is_done(step):
			return "mend" if step in ["trigger", "tell", "play"] and not _wrong().is_empty() else step
	return "play"


func _wrong() -> Array:
	return window.found.filter(func(f: Dictionary) -> bool: return f.level == "error")


## Whether the list says it already. A mission that has just been begun isn't wrong because it has no goal yet.
func covers(f: Dictionary) -> bool:
	var said: Array = window.advice.on(str(f.get("raw", "")))
	var step: String = {"no_map": "map", "no_end": "goal", "no_group": "ours"}.get(said[0] if not said.is_empty() else "", "")
	return step != "" and is_beginning() and not is_done(step)


## How many steps are missing before it can be played.
func left() -> int:
	return NEEDED.filter(func(step: String) -> bool: return not is_done(step)).size()


## What is left before it can be played, in the words of the list.
func missing() -> Array:
	return NEEDED.filter(func(step: String) -> bool: return not is_done(step)).map(func(step: String) -> String: return called(step))


## The check has found something, or nothing any more: the list says so at once.
func follow() -> void:
	if _shown != "" and is_wanted() and next() != _shown:
		window._details.fill.call_deferred()

var _shown := ""        # the step that the list has open


## The whole list, or one line while something is chosen.
func fill(all: VBoxContainer) -> void:
	_shown = ""
	if not is_wanted():
		return
	var now := next()
	_shown = now
	if not desk.chosen.is_empty():
		# "Play it" is at the top already.
		if now == "play":
			return
		var short: Button = parts.button(_say("next.short", {"what": called(now)}), do_it.bind(now), "right", _say("next.do_" + ("ours" if now == "theirs" and mission.led_by_players().size() > 1 else now)))
		short.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS       # with longer words the panel would grow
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
			row.add_child(_sign("good", look.GOOD))
			var text: VBoxContainer = look.column(3)
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			text.add_child(look.paragraph(_say("next.ready"), 2, 14, look.INK, 600))
			text.add_child(look.paragraph(_say("next.about_ready"), 4, 13, look.FAINT))
			row.add_child(text)
			all.add_child(row)
		else:
			for step in STEPS:
				if step == "play" and now == "mend":
					_row(all, now, true)
				_row(all, step, step == now)
		all.add_child(parts.button(_say("next.hide"), hide.bind(true)))
	all.add_child(look.gap(2))
	all.add_child(look.rule())
	all.add_child(look.gap(2))


## The words for a step. With players on both sides nobody is the enemy.
func called(step: String) -> String:
	if step in ["ours", "theirs"] and mission.led_by_players().size() > 1:
		return _say("next.for_side", {"side": mission.title("sides." + _side(step == "ours"))})
	return _say("next.goal_each" if step == "goal" and mission.led_by_players().size() > 1 else "next." + step)


func about(step: String) -> String:
	return _say("next.about_" + ("ours" if step == "theirs" and mission.led_by_players().size() > 1 else step))


func do_it(step: String) -> void:
	match step:
		"map":
			window.open_picker()
		"ours", "theirs":
			window.set_work("mission")
			var side := _side(step == "ours")
			if side == "":
				window._details.mission_details.settings_open = true
				desk.choose([])          # then the sides and who leads them are on the right
				return desk.tell(_say("next.no_side" if step == "theirs" else "next.nobody_leads"))
			desk.side = side
			desk.take_tool("groups", "rifles")
			desk.choose([])
			window.refresh_all()
			desk.tell(_say("next.place_" + step) if mission.led_by_players().size() < 2 else _say("next.place_side", {"side": mission.title("sides." + side)}))
		"goal":
			window.set_work("mission")
			# One that is there already but can't be reached comes first, or it would keep the mission from ever being won.
			var open: Array = mission.ids("goals").filter(func(id: String) -> bool: return _counts(id) and not can_be_reached(id))
			if open.is_empty():
				window.quick.ask_goal()
			else:
				window.choose_thing(open[0])
				desk.tell(_say("next.fill_goal"))
		"trigger":
			window.set_work("mission")
			window.quick.ask_what_happens()
		"tell":
			window.set_work("mission")
			desk.take_layer("briefing")
			window._mission_sheet.page("briefing").begin()
		"mend":
			window._go_to_problem(_wrong()[0])
		"play":
			window.play_it()


func _row(all: VBoxContainer, step: String, is_next: bool) -> void:
	var done := is_done(step)
	var row: HBoxContainer = look.row(10)
	row.add_child(_sign("good" if done else "open", look.GOOD if done else (look.ACCENT if is_next else look.FAINT)))
	var text: VBoxContainer = look.column(3)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(look.paragraph(called(step), 2, 14, look.INK if is_next else look.SOFT, 600 if is_next else 400))
	if is_next:
		text.add_child(look.paragraph(about(step), 4, 13, look.FAINT))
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
	var begun: bool = step == "goal" and mission.ids("goals").any(_counts)
	var text := _say("next.do_" + step if not begun else "next.mend_goal")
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
	return goal is Dictionary and not mission._yes(goal.get("optional")) and not mission._yes(goal.get("once_open"))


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
# A trigger that only loses the mission leaves players without anything to do.
func _ends_well() -> bool:
	var own: Dictionary = mission.all_of("endings")
	var good: Array = ["won"] + own.keys().filter(func(n: Variant) -> bool: return not own[n] is Dictionary or str(own[n].get("result")) != "lost")
	return good.any(func(n: Variant) -> bool: return _uses(mission.all_of("events"), "end", str(n)))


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
