extends Control
## The sheet for the levels a player can pick before the battle. Each one says in percent what it changes for the players'
## side and for the enemy. What isn't set here is as in words.json, and normal is always the battle as it was made.

const WHAT := 190.0
const WIDE := 120.0
const WHOSE := ["ours", "theirs"]

var sheet: Control
var mission: RefCounted:
	get: return sheet.mission
var parts: RefCounted:
	get: return sheet.parts
var look: RefCounted:
	get: return sheet.look

var _scroll: ScrollContainer
var _all: VBoxContainer
var _wrong: VBoxContainer


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_all = look.column(6)
	_scroll = parts.scroll(parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	resized.connect(func() -> void:
		if visible:
			fill.call_deferred())


func tools() -> Array:
	return []


func left() -> void:
	pass


func hint() -> String:
	return say("hint.difficulty")


func key(_event: InputEventKey) -> bool:
	return false


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func show_problems() -> void:
	if not is_instance_valid(_wrong):
		return
	parts.clear(_wrong)
	for f in sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("where", "")).begins_with("difficulty")).slice(0, 6):
		_wrong.add_child(look.paragraph(f.text, 3, 13, look.THEIRS if f.level == "error" else look.WARN))


func fill() -> void:
	var before := _scroll.scroll_vertical
	parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_all.add_child(look.paragraph(say("difficulty.about"), 6, 14, look.SOFT))
	_wrong = look.column(3)
	_all.add_child(_wrong)
	show_problems()
	if mission.led_by_players().size() > 1:
		_all.add_child(look.paragraph(say("difficulty.against"), 4, 15, look.INK))
	else:
		var one_only: bool = mission.has_one_level()
		_all.add_child(parts.choice([[false, say("difficulty.three")], [true, say("difficulty.one")]], one_only, func(on: bool) -> void: mission.set_difficulty("none" if on else null)))
		if not one_only:
			_begins()
			for level in mission.words.get("difficulty", {}).get("usual", {}):
				_level(level)
			_all.add_child(look.paragraph(say("difficulty.more"), 5, 14, look.FAINT))
	_scroll.set_deferred("scroll_vertical", before)


# Which one is chosen before the player has picked any.
func _begins() -> void:
	_all.add_child(look.gap(6))
	_all.add_child(look.label(say("difficulty.begins"), 14, look.INK))
	var some := [["", say("difficulty.begins_last")]]
	for level in mission.words.get("difficulty", {}).get("levels", {}):
		some.append([level, mission.level_name(level)])
	_all.add_child(parts.choice(some, mission.begins_on(), func(to: String) -> void: mission.set_begins(to)))


func _level(level: String) -> void:
	var own: bool = mission.has_own_level(level)
	var now: Dictionary = mission.level(level)
	_all.add_child(look.gap(6))
	var head: HFlowContainer = look.flow(12)
	var title: Label = look.label(mission.level_name(level), 17, look.INK, 620)
	title.custom_minimum_size.x = WHAT if _all.custom_minimum_size.x > 480.0 else 90.0
	head.add_child(title)
	head.add_child(parts.choice([[false, say("difficulty.usual")], [true, say("difficulty.own")]], own, func(on: bool) -> void: mission.set_level(level, now if on else null), true))
	head.add_child(parts.button(say("difficulty.play", {"level": mission.level_name(level)}), func() -> void: sheet.window.play_it(level)))
	_all.add_child(head)
	var says: LineEdit = parts.field(sheet.window.files.words(mission.level_says(level)), func(to: String) -> void: mission.set_level_says(level, to), say("difficulty.says"), 90)
	says.name = "%s_says" % level
	_all.add_child(says)
	var fields: Dictionary = mission.words.get("unit_types", {}).get("fields", {})
	if not own:
		_all.add_child(look.paragraph(_in_words(now, fields), 4, 14, look.SOFT))
	_groups(level)
	if not own:
		return
	var over: HBoxContainer = look.row(12)
	for one in ["", say("difficulty.ours"), say("difficulty.theirs")]:
		var small: Label = look.label(one, 13, look.FAINT, 560)
		small.custom_minimum_size.x = WHAT if one == "" else WIDE
		small.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		over.add_child(small)
	_all.add_child(over)
	for f in fields:
		if fields[f].get("type") == "percent" and not fields[f].get("soon", false):
			_row(level, f, fields[f], now)


# Who is only there on this level, and one more like somebody who is there already.
func _groups(level: String) -> void:
	var row: HFlowContainer = look.flow(6)
	for id in mission.ids("groups"):
		var with: Variant = mission.entry(id).get("with")
		var on: Variant = with.get("difficulty") if with is Dictionary else null
		if on is String and on == level or on is Array and level in on and not "normal" in on:
			row.add_child(parts.button(mission.title(id), func() -> void: sheet.window.choose_thing(id)))
	var more: Button = parts.button(say("difficulty.one_more", {"level": mission.level_name(level)}), Callable(), "plus", say("difficulty.one_more_tip"))
	more.name = "%s_more" % level
	more.pressed.connect(func() -> void: sheet.window.quick.one_more_on(level, more.get_global_rect()))
	row.add_child(more)
	_all.add_child(row)


func _row(level: String, f: String, about: Dictionary, now: Dictionary) -> void:
	var row: HBoxContainer = look.row(12)
	row.tooltip_text = str(about.get("says", ""))
	var name: Label = look.label(str(about.get("menu", f)), 14)
	name.custom_minimum_size.x = WHAT
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name)
	for whose in WHOSE:
		var value: Variant = now[whose].get(f) if now.get(whose) is Dictionary else null
		var percent: float = value if value is int or value is float else 100.0
		var pair: HBoxContainer = look.row(5)
		pair.custom_minimum_size.x = WIDE
		var field: LineEdit = parts.number(percent, about.least, about.most, 1, func(to: float) -> void: mission.set_in_level(level, whose, f, int(to)))
		field.name = "%s_%s_%s" % [level, whose, f]
		if value == null:
			field.add_theme_color_override("font_color", look.FAINT)
		pair.add_child(field)
		var sign: Label = look.label("%", 13, look.FAINT)
		sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pair.add_child(sign)
		row.add_child(pair)
	var range: Label = look.label(say("unit.range", {"least": int(about.least), "most": int(about.most)}), 13, look.FAINT)
	range.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(range)
	_all.add_child(row)


# "Your side: Health 130 %, Nerve 130 %. The enemy: Accuracy 75 %."
func _in_words(changes: Dictionary, fields: Dictionary) -> String:
	var out := []
	for whose in WHOSE:
		var some := []
		for f in changes[whose] if changes.get(whose) is Dictionary else {}:
			var percent: Variant = changes[whose][f]
			if percent is int or percent is float:
				some.append("%s %s\u00a0%%" % [fields.get(f, {}).get("menu", f), parts.number_text(percent)])
		if not some.is_empty():
			out.append("%s: %s." % [say("difficulty." + whose), ", ".join(some)])
	return " ".join(out) if not out.is_empty() else say("difficulty.nothing")
