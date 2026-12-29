extends RefCounted
## The right side while the mission is worked on: what the chosen group, area, person, trigger or step is, and
## everything that can be set on it. `details.gd` owns the panel and calls `fill`.

const ROOM := 172.0
const HAPPENS := 8

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var desk: RefCounted:
	get: return window.desk
var mission: RefCounted:
	get: return window.mission
var tell: RefCounted:
	get: return window.tell
var blank: RefCounted:
	get: return window.blank

var name_field: LineEdit
var _all: VBoxContainer
var _id := ""


func say(key: String, values := {}) -> String:
	return look.say("map." + key, values)


func fill(all: VBoxContainer) -> void:
	_all = all
	name_field = null
	_id = desk.chosen[0] if not desk.chosen.is_empty() else ""
	if desk.chosen.size() > 1:
		_several()
		return
	# What was chosen may be gone, because it was taken back.
	if _id == "" or mission.entry(_id) == null:
		if desk.layer == "triggers":
			_about_triggers()
		else:
			_mission()
		return
	var e: Dictionary = mission.entry(_id)
	if not desk.spots.is_empty():
		_step(e, desk.spots[0])
		return
	match mission.part_of(_id):
		"groups": _group(e)
		"places": _place(e)
		"events", "own_steps": _trigger(e)
		"people": _person(e)
		"goals": _goal(e)
		"values": _value(e)
		"talks": _talk(e)
		"music": _music(e)
		"sounds": _sound(e)
		"seats": _seat(e)
		"posts": _post(e)
		"unit_types": _unit_type(e)
		"endings": _ending(e)
		"achievements": _achievement(e)


# --- Rows ----------------------------------------------------------------------------------------

func _heading(text: String) -> void:
	_all.add_child(look.heading(text))


func _change(fields: Dictionary) -> void:
	if desk.chosen_locked():
		desk.tell(say("hint.locked"))
		return
	mission.change(_id, fields)


func _to_side(some: Array, side: String) -> void:
	if desk.chosen_locked():
		desk.tell(say("hint.locked"))
	else:
		mission.to_side(some, side)


## The name that people read.
func _name(e: Dictionary, key := "name") -> void:
	name_field = parts.field(mission.title(_id), func(text: String) -> void:
		text = text.strip_edges()
		if text == "" or text == e.get(key):
			return
		if key != "name" or desk.chosen_locked():
			_change({key: text})
			return
		var before := _id
		var now: String = mission.call_it(before, text)
		if now != before:
			# Unless the click that ended the writing has chosen something else.
			(func() -> void:
				if desk.chosen in [[], [before]]:
					desk.choose([now])).call_deferred(), "", 48 if key == "name" or mission.part_of(_id) == "achievements" else 200)
	name_field.add_theme_font_override("font", look.font(600))
	name_field.add_theme_font_size_override("font_size", 16)
	name_field.tooltip_text = say("one.short_name", {"name": mission.name_of(_id)})
	_all.add_child(name_field)


## For what has only the name in the file. Everything that uses it gets the new one.
func _short_name() -> void:
	var before: String = mission.title(_id)
	name_field = parts.field(before, func(text: String) -> void:
		text = text.strip_edges()
		if text == "" or text == before:
			return
		var now: String = desk.edits.rename(_id, short_name(text))
		if now == "":
			desk.tell(desk.edits.why)
			window._details.fill.call_deferred()
		else:
			desk.choose.call_deferred([now]), "", 48)
	name_field.add_theme_font_override("font", look.font(600))
	name_field.add_theme_font_size_override("font_size", 16)
	name_field.tooltip_text = say("one.short_name", {"name": mission.name_of(_id)})
	_all.add_child(name_field)


## "Bridge is taken!" becomes bridge_is_taken.
static func short_name(text: String) -> String:
	var out := ""
	for c in text.to_lower():
		out += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")


func _note(e: Dictionary) -> void:
	_all.add_child(look.gap(2))
	_all.add_child(parts.note(str(e.get("note", "")), func(text: String) -> void: _change({"note": text if text != "" else null}), say("one.note"), 200))


func _pair(text: String, what: Control) -> void:
	what.custom_minimum_size.x = maxf(what.custom_minimum_size.x, ROOM)
	what.size_flags_horizontal = Control.SIZE_SHRINK_END
	_all.add_child(parts.pair(text, what))


func _tall(text: String, what: Control) -> void:
	var made: VBoxContainer = look.column(5)
	made.add_child(look.paragraph(text, 2, 14, look.SOFT))
	made.add_child(what)
	_all.add_child(made)


## A blank on the right: it opens the same list as in a sentence.
func _blank(text: String, kind: String, value: Variant, done: Callable, can_go := true, usual := "", more := [], field := "") -> Button:
	var bit := {"spot": "", "field": field, "kind": kind, "value": value}
	if usual != "":
		bit["usual"] = usual
	var made: Button = blank.chip(bit, func(chip: Button) -> void: blank.ask(chip.get_global_rect(), kind, value, done, can_go, more, field), 14)
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	made.clip_text = true
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	made.custom_minimum_size.y = 30
	_pair(text, made)
	return made


## As `_blank`, for a list of one's own: [[value, text, small words], ...].
func _choose(text: String, shown: String, usual: bool, all: Array, done: Callable) -> void:
	var made: Button = parts.button(shown, Callable())
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	made.clip_text = true
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if usual:
		made.add_theme_color_override("font_color", look.SOFT)
	made.pressed.connect(func() -> void: blank.choose_from(made.get_global_rect(), all, say("list.search"), done))
	_pair(text, made)


func _yes_no(text: String, on: bool, done: Callable, yes := "yes", no := "no") -> void:
	_tall(text, parts.choice([[false, say(no)], [true, say(yes)]], on, done))


# What the host may change from above while the mission runs.
func _gods_eye(s: Dictionary) -> void:
	var parts_: Dictionary = mission.words.get("gods_eye", {}).get("parts", {})
	if parts_.is_empty():
		return
	var now: Variant = s.get("gods_eye", "yes")
	var some: bool = now is Array
	_tall(say("mission.gods_eye"), parts.choice([["yes", say("mission.gods_eye.yes")], ["some", say("mission.gods_eye.some")], ["limits", say("mission.gods_eye.limits")], ["no", say("mission.gods_eye.no")]], "some" if some else "limits" if now is Dictionary else now, func(to: String) -> void:
		if to == "limits":
			_to_limits("")
		elif (to == "some") != some or not some and to != now:
			desk.edits.set_part(["gods_eye"], null if to == "yes" else to if to == "no" else parts_.keys())))
	_eye_parts(now if some else [], some, func(next: Array) -> void: desk.edits.set_part(["gods_eye"], next if not next.is_empty() else "no"))


# They have a page of their own. Without any yet, it offers ready-made ones.
func _to_limits(seat: String) -> void:
	desk.choose([])
	desk.take_layer("limits")
	window._mission_sheet.page("limits").show_for(seat)


func _eye_parts(now: Array, shown: bool, done: Callable) -> void:
	var all: Dictionary = mission.words.gods_eye.parts
	for one in all if shown else {}:
		var check: Button = parts.check(all[one].menu, one in now, func(on: bool) -> void:
			done.call(all.keys().filter(func(p: String) -> bool: return p in now and p != one or on and p == one)))
		check.tooltip_text = all[one].says
		_all.add_child(check)


# Whether a role can change the battle from above. One on no side can do nothing else, so there it can't be off.
func _eye_of_role(e: Dictionary, above: bool) -> void:
	var now: Variant = e.get("gods_eye")
	var is_now: String = "some" if now is Array else "limits" if now is Dictionary else "yes" if now != null else "no"
	var ways := [["yes", say("mission.gods_eye.yes")], ["some", say("mission.gods_eye.some")], ["limits", say("mission.gods_eye.limits")]]
	_tall(say("seat.gods_eye"), parts.choice(ways if above else [["no", say("mission.gods_eye.no")]] + ways, is_now, func(to: String) -> void:
		if to == "limits":
			_to_limits(mission.name_of(_id))
		elif to != is_now:
			_change({"gods_eye": mission.words.gods_eye.parts.keys() if to == "some" else to if to == "yes" else null})))
	_eye_parts(now if now is Array else [], now is Array, func(next: Array) -> void:
		if next.is_empty() and above:
			window.toast(say("seat.eye_last"), 6.0)
			window._details.fill.call_deferred()
			return
		_change({"gods_eye": next if not next.is_empty() else null}))
	_yes_no(say("seat.host"), e.get("host") is bool and e.host, func(on: bool) -> void:
		if desk.chosen_locked():
			desk.tell(say("hint.locked"))
		else:
			mission.to_host(_id, on))
	_all.add_child(look.paragraph(say("seat.host_about"), 4, 13, look.FAINT))


# Which scenario of the pack the closing screen offers. A mission of a campaign has its ways there.
func _next_one(s: Dictionary) -> void:
	var others: Dictionary = window.files.rest_of_pack().get("scenarios", {}) if window.files.is_mine() else {}
	var now: Variant = s.get("next")
	if now == null and (others.is_empty() or not window.files.pack_reader().campaigns.is_empty()):
		return
	var called := func(n: String) -> String: return window.files.words(others[n].get("title", n)) if others.has(n) else n
	var some := [[null, say("mission.next_usual"), ""]]
	for n in others:
		some.append([n, called.call(n), n])
	_choose(say("mission.next"), called.call(now) if now is String else say("mission.next_usual"), now == null, some, func(to: Variant) -> void: desk.edits.set_part(["next"], to))
	_all.add_child(look.paragraph(say("mission.next_tip"), 3, 13, look.FAINT))


# --- The mission itself --------------------------------------------------------------------------

func _mission() -> void:
	var s: Dictionary = desk.edits.scenario
	_heading(say("mission.title"))
	var title: LineEdit = parts.field(mission.read(s.get("title", "")), func(text: String) -> void: desk.edits.set_part(["title"], text), "", 60)
	title.add_theme_font_override("font", look.font(600))
	title.add_theme_font_size_override("font_size", 16)
	name_field = title
	_all.add_child(title)
	if window.can_be_shared():
		_all.add_child(parts.button(say("share.open"), window.share_it, "", say("share.about")))
	# Hardly anybody needs the settings before the mission has soldiers and a goal. Until then one sentence says how they are.
	if window.first_steps.is_beginning() and not settings_open:
		_all.add_child(look.paragraph(_settings_in_words(s), 6, 13, look.SOFT))
		_all.add_child(parts.button(say("mission.settings"), func() -> void:
			settings_open = true
			window._details.fill(), "down"))
		_all.add_child(look.gap(4))
		if desk.layer == "groups":
			_lists()
		return _keys()
	_all.add_child(parts.note(mission.read(s.get("about", "")), func(text: String) -> void: desk.edits.set_part(["about"], text if text != "" else null), say("mission.about"), 300))
	if window.has_light():
		_all.add_child(window.light_row())
	var minutes: float = s.minutes if s.get("minutes") is float or s.get("minutes") is int else 20.0
	_all.add_child(parts.pair(say("mission.minutes"), parts.number(minutes, 1, 600, 1, func(now: float) -> void: desk.edits.set_part(["minutes"], int(now)))))
	_next_one(s)
	var by_events: bool = s.get("ends_by") is String and s.ends_by == "events"
	_tall(say("mission.ends_by"), parts.choice([[false, say("mission.by_goals")], [true, say("mission.by_events")]], by_events, func(on: bool) -> void: desk.edits.set_part(["ends_by"], "events" if on else null)))
	_tall(say("mission.wiped_out"), parts.choice([[false, say("mission.wiped_lost")], [true, say("mission.wiped_goes_on")]], parts.same(s.get("wiped_out"), "goes_on"), func(on: bool) -> void: desk.edits.set_part(["wiped_out"], "goes_on" if on else null)))
	_yes_no(say("mission.losses"), not is_same(s.get("losses"), false), func(on: bool) -> void: desk.edits.set_part(["losses"], null if on else false), "mission.losses_shown", "mission.losses_hidden")
	for n in mission.all_of("sides"):
		var side: Variant = mission.all_of("sides")[n]
		var led: Variant = side.get("led_by") if side is Dictionary else null
		if side is Dictionary:
			var called: LineEdit = parts.field(mission.title("sides." + str(n)), func(text: String) -> void:
				if text.strip_edges() != "":
					desk.edits.set_part(["sides", n, "name"], text.strip_edges())
				else:
					window._details.fill.call_deferred(), "", 48)
			called.tooltip_text = say("mission.side_name")
			called.custom_minimum_size.x = ROOM
			called.size_flags_horizontal = Control.SIZE_SHRINK_END
			_all.add_child(parts.pair(say("mission.side_called", {"side": mission.readable(str(n))}), called))
		_tall(say("mission.led_by"), parts.choice([["players", say("led.player")], ["story", say("led.story")], ["ai", say("led.ai")]], led, func(now: String) -> void:
			var told: String = mission.lead_side(str(n), now)
			if told != "":
				window.toast(told, 8.0)))
		if mission.all_of("sides").size() > 2:
			_all.add_child(parts.button(say("mission.drop_side", {"side": mission.title("sides." + str(n))}), func() -> void:
				var why: String = mission.why_keep_side(str(n))
				if why != "":
					window.toast(why, 8.0)
				else:
					mission.drop_side(str(n))))
	if mission.may_add_side():
		var more: Button = parts.button(say("mission.add_side"), func() -> void:
			var made: String = mission.add_side()
			if made != "":
				window.toast(say("mission.side_added", {"side": mission.title("sides." + made)}), 8.0))
		more.tooltip_text = say("mission.add_side_tip")
		_all.add_child(more)
	_gods_eye(s)
	_yes_no(say("mission.dismount"), is_same(s.get("dismount"), true), func(on: bool) -> void: desk.edits.set_part(["dismount"], true if on else null), "on", "off")
	_all.add_child(look.paragraph(say("mission.dismount_tip"), 5, 13, look.FAINT))
	_tall(say("mission.colours"), parts.choice([[false, say("mission.colours.who")], [true, say("mission.colours.side")]], parts.same(s.get("colours"), "by_side"), func(on: bool) -> void: desk.edits.set_part(["colours"], "by_side" if on else null)))
	_all.add_child(look.paragraph(say("mission.colours_tip"), 4, 13, look.FAINT))
	_all.add_child(look.gap(4))
	if desk.layer == "groups":
		_lists()
	_heading(say("mission.full"))
	var men := 0
	for n in mission.all_of("groups"):
		var units: Variant = mission.all_of("groups")[n].get("units") if mission.all_of("groups")[n] is Dictionary else null
		for unit in units if units is Array else []:
			men += mission.men_in(unit)
	var limits: Dictionary = mission.words.get("limits", {})
	_all.add_child(look.paragraph(say("mission.counts", {"men": men, "most_men": int(limits.get("men", 600)), "groups": mission.all_of("groups").size(), "most_groups": int(limits.get("groups", 200))}), 3, 13, look.SOFT))
	_all.add_child(look.gap(4))
	if not window.can_be_shared() or window.files.is_mine():
		_heading(say("share.title"))
		_all.add_child(look.paragraph(say("share.about"), 6, 13, look.SOFT))
	if not window.can_be_shared():
		_all.add_child(parts.button(say("share.open"), window.share_it))
	if window.files.is_mine():
		_all.add_child(parts.button(say("share.folder"), func() -> void: window.share.copy_path(window.files.folder)))
	_all.add_child(look.gap(4))
	if window.first_steps.hidden or window.played:
		_all.add_child(parts.button(say("next.show"), window.first_steps.hide.bind(false)))
		_all.add_child(look.gap(4))
	_keys()


## Whether the maker has opened the settings of a mission that is still being begun.
var settings_open := false


# "About 20 minutes. It ends by its goals. West: a player. East: the game's AI."
func _settings_in_words(s: Dictionary) -> String:
	var out := [say("mission.in_words", {"minutes": int(s.minutes) if s.get("minutes") is float or s.get("minutes") is int else 20,
		"ends": say("mission.ends_events" if mission.same_text(s.get("ends_by"), "events") else "mission.ends_goals")})]
	var sides: Dictionary = mission.all_of("sides")
	for n in sides.keys().slice(0, 6):
		var led: String = str(sides[n].get("led_by", "")) if sides[n] is Dictionary else ""
		if led in ["players", "ai", "story"]:
			var roles: int = mission.ids("seats").filter(func(id: String) -> bool: return mission.side_of(id) == str(n)).size()
			var who: String = say("mission.led.several", {"count": mini(roles, 3)}) if led == "players" and roles > 1 else say("mission.led." + led)
			out.append("%s: %s." % [mission.title("sides." + str(n)), who])
	return " ".join(out)


func _keys() -> void:
	_heading(say("info.keys"))
	# Beside a list, those for the map would do nothing.
	for i in range(1, 13) if not window._mission_sheet.visible else [1, 2, 4, 5, 6, 8]:
		window._details.key_line(say("mission.key_%d" % i))


func _several() -> void:
	_heading(desk.say("many.chosen"))
	_all.add_child(look.label(desk.say("many.triggers" if desk.chosen.all(func(id: String) -> bool: return mission.row_of(id) == "triggers") else "many.count", {"count": desk.chosen.size()}), 19, look.INK, 640))
	var groups: bool = desk.chosen.all(func(id: String) -> bool: return mission.part_of(id) == "groups")
	if groups:
		var sides := {}
		for id in desk.chosen:
			sides[mission.side_of(id)] = true
		_tall(say("one.side"), parts.choice(window.side_choices(), sides.keys()[0] if sides.size() == 1 else null, func(now: String) -> void: _to_side(desk.chosen, now)))
		_led_together()
		_tall(say("group.start"), parts.choice([[false, say("group.there")], [true, say("group.waits")]], _in_common(func(e: Dictionary) -> Variant: return mission._yes(e.get("waits"))), func(on: bool) -> void: _change_all(func(_e: Dictionary) -> Dictionary: return {"waits": true if on else null})))
		_men_together()
		_order_together()
		var all_groups: Array = desk.chosen.map(func(id: String) -> String: return mission.name_of(id))
		_all.add_child(look.gap(4))
		_all.add_child(parts.button(say("ready.open"), window.ready_made.open, "plus", "T"))
		if window.quick.can_destroy_all(desk.chosen):
			_all.add_child(parts.button(say("goal.these"), window.quick.destroy_all.bind(desk.chosen.duplicate()), "plus", "G"))
		_all.add_child(parts.button(say("lists.make"), func() -> void: _new_list(all_groups), "plus", say("lists.about")))
	if desk.chosen.all(func(id: String) -> bool: return mission.row_of(id) == "triggers"):
		_triggers_together()
	if desk.chosen.all(func(id: String) -> bool: return mission.part_of(id) == "goals"):
		_goals_together()
	_all.add_child(look.gap(4))
	if desk.chosen.all(func(id: String) -> bool: return mission.part_of(id) != "seats"):
		_all.add_child(parts.button(say("menu.duplicate"), window.duplicate_chosen))
	_all.add_child(parts.button(say("menu.remove"), window.remove_chosen, "trash"))


func _triggers_together() -> void:
	var folder: Variant = _in_common(func(e: Dictionary) -> Variant: return mission.read(e.get("folder", "")))
	var field: LineEdit = parts.field(folder if folder is String else "", func(text: String) -> void:
		if folder != null or text != "":
			_change_all(func(_e: Dictionary) -> Dictionary: return {"folder": text if text != "" else null}), say("many.differ") if folder == null else "", 40)
	_all.add_child(parts.pair(say("trigger.folder"), field))
	if not desk.chosen.all(func(id: String) -> bool: return mission.part_of(id) == "events"):
		return
	_tall(say("trigger.listens"), parts.choice([[false, say("trigger.from_start")], [true, say("trigger.off")]], _in_common(func(e: Dictionary) -> Variant: return mission._yes(e.get("off"))), func(on: bool) -> void: _change_all(func(_e: Dictionary) -> Dictionary: return {"off": true if on else null})))
	if not mission.stages().is_empty():
		var now: Variant = _in_common(func(e: Dictionary) -> Variant: return str(e.get("stage", "")))
		_tall(say("trigger.stage"), parts.chooser(([[null, say("many.differ")]] if now == null else []) + [["", say("trigger.any_stage")]] + mission.stages().map(func(n: String) -> Array: return [n, mission.readable(n)]), now, func(to: Variant) -> void:
			if to != null:
				_change_all(func(_e: Dictionary) -> Dictionary: return {"stage": to if to != "" else null})))
	if window.same_for.can(desk.chosen):
		_all.add_child(parts.button(say("same_for.open"), window.same_for.open, "plus", say("same_for.tip")))


# Three goals that come together, such as those of a rescue, are often one bonus.
func _goals_together() -> void:
	_tall(say("goal.needed"), parts.choice([[true, say("yes")], [false, say("no")]], _in_common(func(e: Dictionary) -> Variant: return not mission._yes(e.get("optional"))), func(on: bool) -> void:
		_change_all(func(_e: Dictionary) -> Dictionary: return {"optional": null} if on else {"optional": true, "once_open": null})))


# What all chosen groups have alike, or null if they differ. `what` gives it for one of them.
func _in_common(what: Callable) -> Variant:
	var all: Array = desk.chosen.map(func(id: String) -> Variant: return what.call(mission.entry(id)))
	return all[0] if all.all(func(one: Variant) -> bool: return parts.same(one, all[0])) else null


## `how` gets each chosen group and gives the fields that change. Together they are one step for undo.
func _change_all(how: Callable) -> void:
	if desk.chosen_locked():
		desk.tell(say("hint.locked"))
		return
	mission._as_one(desk.say("do.change"), func() -> void:
		for id in desk.chosen:
			var fields: Dictionary = how.call(mission.entry(id))
			if not fields.is_empty():
				mission.change(id, fields))


func _led_together() -> void:
	var acts: Array = ["defend", "hunt", "wait", "orders", "frozen"]
	# Each goes to a player of its own side, so there has to be one for all of them.
	if desk.chosen.all(func(id: String) -> bool: return mission.first_seat(mission.side_of(id)) != ""):
		acts.push_front("player")
	_tall(say("group.acts"), parts.choice(acts.map(func(one: String) -> Array: return [one, say("acts." + one)]), _in_common(mission.acts), func(now: String) -> void:
		_act(desk.chosen.duplicate(), now)))


## What these groups do from the start: who leads them and the order that goes with it, in one step.
func _act(groups: Array, now: String) -> void:
	if desk.chosen_locked():
		desk.tell(say("hint.locked"))
		return
	mission._as_one(desk.say("do.change"), func() -> void:
		for id in groups:
			var e: Dictionary = mission.entry(id)
			if mission.acts(e) == now:
				continue
			var order: Variant = e.get("order")
			var word: String = str(order.get("do")) if order is Dictionary else ""
			if e.has("prisoner") and now != "frozen":
				mission.change(id, {"prisoner": null})
			match now:
				"player":
					mission.change(id, {"owner": null, "seat": mission.first_seat(mission.side_of(id))})
				"defend":
					mission.change(id, {"owner": "story", "seat": null, "order": desk.hold_there(id)})
				"orders":
					mission.change(id, {"owner": "story", "seat": null, "order": null if word == "hold" else order})
				"wait", "frozen":
					mission.change(id, {"owner": "story" if now == "wait" else "frozen", "seat": null, "order": null if now == "wait" else order})
				"hunt":
					# With the order to hold they would be told to stay and to go.
					mission.change(id, {"owner": "ai", "seat": null, "order": null if word == "hold" else order})
	)
	# Which order is asked for at once.
	if now == "orders" and mission.entry(groups[0]).get("order") == null:
		_ask_order = true
		window._details.fill()

var _ask_order := false


# Only for groups of one squad each, because of several nobody can tell which is meant.
func _men_together() -> void:
	if not desk.chosen.all(func(id: String) -> bool:
		var units: Variant = mission.entry(id).get("units")
		return units is Array and units.size() == 1 and units[0] is String and not mission.is_vehicle(units[0])):
		return
	var men: Variant = _in_common(func(e: Dictionary) -> Variant: return mission.men_in(e.units[0]))
	var field: LineEdit = parts.number(men if men != null else 0, 1, 40, 1, func(now: float) -> void:
		_change_all(func(e: Dictionary) -> Dictionary: return {"units": ["%s:%d" % [e.units[0].get_slice(":", 0), int(now)]]}))
	if men == null:
		field.text = ""
		field.placeholder_text = say("many.differ")
	_pair(say("group.men"), field)


func _order_together() -> void:
	var order: Variant = _in_common(func(e: Dictionary) -> Variant: return e.get("order", false))
	var does: Variant = order.get("do") if order is Dictionary else null
	_blank(say("group.order"), "order", does, func(now: Variant) -> void:
		_change_all(func(e: Dictionary) -> Dictionary:
			return {"order": order_for(e.order if e.get("order") is Dictionary else {}, now) if now != null else null}), true, say("many.differ" if order == null else "group.no_order"))
	if does is String:
		_order_fields(order, func(now: Dictionary) -> void: _change_all(func(_e: Dictionary) -> Dictionary: return {"order": now.duplicate(true)}))


# --- Several groups under one name ---------------------------------------------------------------

func _lists() -> void:
	_heading(say("lists.title"))
	_all.add_child(look.paragraph(say("lists.about"), 5, 13, look.FAINT))
	var lists: Dictionary = mission.lists()
	for n in lists.keys().slice(0, 40):
		var row: HBoxContainer = look.row(4)
		var name: LineEdit = parts.field(mission.readable(n), func(text: String) -> void:
			if text.strip_edges() == "" or text == mission.readable(n):
				return
			if desk.edits.rename("lists." + n, short_name(text)) == "":
				desk.tell(desk.edits.why)
				window._details.fill.call_deferred(), "", 40)
		row.add_child(name)
		row.add_child(parts.button("", func() -> void: mission.set_list(n, []), "trash", say("menu.remove")))
		_all.add_child(row)
		_blank(say("lists.groups"), "groups", lists[n], func(now: Variant) -> void:
			if now is Array and not now.is_empty():
				mission.set_list(n, now), false)
	_all.add_child(look.gap(4))


func _new_list(groups: Array) -> void:
	window.ask_for_text(say("lists.ask"), "", say("ok"), func(text: String) -> void:
		mission.set_list(mission.free_name("lists", text), groups)
		desk.tell(say("lists.made")))


# --- Groups and places ---------------------------------------------------------------------------

func _group(e: Dictionary) -> void:
	_heading(say("group.of", {"side": mission.title("sides." + str(e.get("side", "")))}))
	_name(e)
	var units: Array = e.units if e.get("units") is Array else []
	var made: VBoxContainer = look.column(4)
	for i in units.size():
		var row: HBoxContainer = look.row(4)
		var vehicle: bool = mission.is_vehicle(units[i])
		var kind := str(units[i]).get_slice(":", 0)
		var pick: OptionButton = parts.chooser(mission.all_units().keys().map(func(k: String) -> Array: return [k, mission.unit_name(k)]), kind, func(now: String) -> void: _set_unit(i, now))
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.fit_to_longest_item = false          # or the panel grows, and the map jumps to the side
		pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		pick.tooltip_text = mission.unit_name(kind)
		row.add_child(pick)
		if not vehicle:
			var men: LineEdit = parts.number(mission.men_in(units[i]), 1, 40, 1, func(now: float) -> void: _set_unit(i, "%s:%d" % [kind, int(now)]))
			men.custom_minimum_size.x = 44
			men.tooltip_text = say("group.men")
			row.add_child(men)
			var word: Label = look.label(say("group.men_short"), 14, look.SOFT)
			word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(word)
		if units.size() > 1:
			row.add_child(parts.button("", _set_unit.bind(i, ""), "cross", say("menu.remove")))
		made.add_child(row)
	made.add_child(parts.button(say("group.add_unit"), func() -> void: _new_units(units + [units[-1] if not units.is_empty() and mission.is_vehicle(units[-1]) else "rifles"]), "plus"))
	_tall(say("group.units"), made)
	_tall(say("one.side"), parts.choice(window.side_choices(), e.get("side"), func(now: String) -> void: _to_side([_id], now)))
	var seats: Array = mission.all_of("seats").keys().filter(func(n: Variant) -> bool: return parts.same(mission.all_of("seats")[n].get("side") if mission.all_of("seats")[n] is Dictionary else null, e.get("side")))
	var acts: Array = ["defend", "hunt", "wait", "orders", "frozen"]
	if not seats.is_empty():
		acts.push_front("player")
	_tall(say("group.acts"), parts.choice(acts.map(func(one: String) -> Array: return [one, say("acts." + one)]), mission.acts(e), func(now: String) -> void:
		_act([_id], now)))
	_all.add_child(look.paragraph(mission.does_what(e, e.get("order")), 5, 13, look.FAINT))
	if mission.leader(e) == "frozen" and not units.any(mission.is_vehicle) and not e.has("rides"):
		var hands_up: Button = parts.check(say("group.prisoner"), mission._yes(e.get("prisoner")), func(on: bool) -> void: _change({"prisoner": true if on else null}))
		hands_up.tooltip_text = say("group.prisoner_tip")
		_all.add_child(hands_up)
	if mission.leader(e) == "player" and seats.size() > 1:
		_tall(say("group.seat"), parts.choice(seats.map(func(n: String) -> Array: return [n, mission.title("seats." + n)]), e.get("seat"), func(now: String) -> void: _change({"seat": now})))
	var order: Variant = e.get("order")
	var does: Variant = order.get("do") if order is Dictionary else null
	if mission.leader(e) != "player" or order != null:
		_blank(say("group.order"), "order", does, func(now: Variant) -> void:
			_order_to(now), true, say("group.no_order"))
		if _ask_order and does == null:
			var chip: Node = _all.get_child(-1).get_child(-1)
			(func() -> void:
				if is_instance_valid(chip) and chip.is_inside_tree():
					chip.pressed.emit()).call_deferred()
		_ask_order = false
		if does is String:
			_order_fields(order, func(now: Dictionary) -> void: _change({"order": now}))
		if window.quick.goes_round(_id) or window.quick.can_go_round(_id):
			var round_: Button = parts.check(say("group.round"), window.quick.goes_round(_id), func(on: bool) -> void:
				if on:
					window.quick.go_round([_id])
				else:
					window.quick.go_once(_id))
			round_.tooltip_text = say("group.round_tip")
			_all.add_child(round_)
	_tall(say("group.start"), parts.choice([[false, say("group.there")], [true, say("group.waits")]], mission._yes(e.get("waits")), func(on: bool) -> void: _change({"waits": true if on else null})))
	if mission._yes(e.get("waits")):
		_comes_when()
	var people: Array = e.people if e.get("people") is Array else []
	_blank(say("group.people"), "persons", people if not people.is_empty() else null, func(now: Variant) -> void: _join(now if now is Array else []), true, say("group.nobody"))
	_all.add_child(parts.button(say("new.people"), _new_person, "plus"))
	if e.get("at") is String:
		_blank(say("group.at"), "place", e.at, func(now: Variant) -> void: _change({"at": now}), false)
	_seldom(e)
	_happens()
	_buttons()


# What brings a group or goal that comes later. Without a trigger the question for it stands right here.
func _comes_when() -> void:
	var by: Array = window.quick.senders_of(_id)
	for id in by.slice(0, 3):
		var to: Button = parts.button(tell.event(mission.entry(id)).when, window.choose_thing.bind(id), "", say("comes.open", {"trigger": mission.title(id)}))
		to.alignment = HORIZONTAL_ALIGNMENT_LEFT
		to.clip_text = true
		to.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_tall(say("comes.when"), to)
	if by.is_empty():
		var late := _id
		var ask: Button = blank.chip({"spot": "", "field": "", "kind": "when", "value": null}, func(chip: Button) -> void: window.quick.ask_when(late, chip.get_global_rect()), 14)
		ask.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ask.custom_minimum_size.y = 30
		_pair(say("comes.when"), ask)


## What most groups never need, behind one button. It is open by itself where something of it is set, and stays as the maker left it.
var _more := false

func _seldom(e: Dictionary) -> void:
	var is_set: bool = e.has("players") or e.has("rides") or mission.choices_and_level().any(func(one: Dictionary) -> bool: return not mission.picked_for(e, one.value).is_empty())
	if not _more and not is_set:
		_all.add_child(parts.button(say("group.seldom"), func() -> void:
			_more = true
			window._details.fill(), "down"))
		return
	if e.get("side") in mission.led_by_players():
		_tall(say("group.players"), parts.choice([[null, say("group.players.usual")], [true, say("group.players.always")], [false, say("group.players.never")]], e.get("players"), func(now: Variant) -> void: _change({"players": now})))
	_only_after(e)
	var carriers: Array = mission.can_carry(_id)
	if e.has("rides") or not carriers.is_empty():
		_choose(say("group.rides"), mission.shown("group", e.rides) if e.get("rides") is String else say("group.on_foot"), not e.has("rides"),
			[[null, say("group.on_foot"), ""]] + carriers.map(func(id: String) -> Array: return [mission.name_of(id), mission.title(id), ""]), _get_in)


# Whoever gets out stands where the vehicle does.
func _get_in(carrier: Variant) -> void:
	var at: Variant = mission.stands(_id)
	_change({"rides": carrier, "at": null} if carrier != null else {"rides": null, "at": [roundi(at.x), roundi(at.y)] if at != null else [0, 0]})


func _set_unit(i: int, now: String) -> void:
	var units: Array = mission.entry(_id).units.duplicate()
	if now == "":
		units.remove_at(i)
	else:
		units[i] = now
	_new_units(units)


func _new_units(units: Array) -> void:
	if desk.chosen_locked():
		desk.tell(say("hint.locked"))
	else:
		mission.set_units(_id, units)
		if not mission.recounted.is_empty():
			var names: Array = mission.recounted.slice(0, 3).map(func(id: String) -> String: return say("group.counted_one", {"what": mission.title(id)}))
			window.toast(say("group.counted", {"what": ", ".join(names)}), 8.0)


# Whoever joins this group leaves the one before, and is a soldier from now on.
func _join(now: Array) -> void:
	var group := _id
	mission._as_one(say("do.change_one", {"what": mission.title(group)}), func() -> void:
		for person in now:
			var before: String = mission.group_with(person)
			if before != "" and before != group:
				var others: Array = mission.entry(before).people.duplicate()
				others.erase(person)
				mission.change(before, {"people": others if not others.is_empty() else null})
			var e: Variant = mission.entry("people." + str(person))
			if e != null and not mission._yes(e.get("soldier")):
				mission.change("people." + str(person), {"soldier": true})
		mission.change(group, {"people": now if not now.is_empty() else null}))


func _new_person() -> void:
	desk.take_tool("", "")          # the unit that was just placed: the next click means the person
	mission._as_one(say("do.add", {"what": say("one.person")}), func() -> void:
		var made := _person_in(_id, say("new.person_name"), say("one.person"))
		if made != "":
			desk.choose.call_deferred([made])
			window._details.focus_name.call_deferred())


# Makes one of this group's men somebody with a name. Gives the id, or "" when there is no more room.
func _person_in(group: String, called: String, file_name: String) -> String:
	var e: Dictionary = mission.entry(group)
	var people: Array = e.people.duplicate() if e.get("people") is Array else []
	var person := {"name": called, "side": e.get("side"), "soldier": true}
	# Beside vehicles there is no man who could be the person, so one comes along.
	if e.get("units") is Array and not e.units.is_empty() and e.units.all(mission.is_vehicle):
		person["class"] = "rifles"
	var made: String = mission.add("people", person, file_name)
	if made == "":
		desk.tell(desk.edits.why)
		return ""
	mission.change(group, {"people": people + [mission.name_of(made)]})
	return made


## An order with another word keeps only what still fits.
func order_for(before: Dictionary, now: String) -> Dictionary:
	var made := before.duplicate(true)
	made["do"] = now
	var about: Dictionary = mission.words.get("orders", {}).get(now, {})
	var fits: Array = about.get("needs", []) + about.get("may", ["forced", "spread"])
	for key in ["place", "along", "vehicle", "forced", "spread", "for", "rounds", "quiet"]:
		if made.has(key) and not key in fits:
			made.erase(key)
	return made


# The first order of the chosen group, null for none.
func _order_to(word: Variant) -> void:
	var before: Variant = mission.entry(_id).get("order")
	var next: Variant = order_for(before if before is Dictionary else {}, word) if word != null else null
	_ask_next = _id
	mission._as_one(say("do.order"), func() -> void: _change({"order": _where_they_stand(next)}))


# Who is told to hold a place mostly stands in it already, so that one is filled in.
func _where_they_stand(order: Variant) -> Variant:
	if not order is Dictionary or str(order.get("do")) != "hold" or order.has("place"):
		return order
	var at: Variant = mission.stands(_id)
	if not at is Vector2:
		return order
	var area: String = desk.area_at(at)
	if area == "":
		area = desk.area_on_town_at(at)
	if area != "":
		order["place"] = mission.name_of(area)
	return order


## The group whose order was just chosen: what the order still needs is asked for at once.
var _ask_next := ""

func _order_fields(order: Dictionary, done: Callable, base := "") -> void:
	var asks := _ask_next == _id and _id != ""
	_ask_next = ""
	var about: Dictionary = mission.words.get("orders", {}).get(str(order.get("do")), {})
	var kinds: Dictionary = tell.fields("order", "steps", order)
	var needs: Array = about.get("needs", [])
	for key in needs + about.get("may", []):
		if not kinds.has(key):
			continue
		# A place or a path: whichever is there already, or else both are offered.
		if key in needs and needs.size() > 1 and not order.has(key) and needs.any(func(other: String) -> bool: return order.has(other)):
			continue
		_field(key, kinds[key], order.get(key), not key in needs, func(now: Variant) -> void:
			var made := order.duplicate(true)
			if now == null:
				made.erase(key)
			else:
				made[key] = now
			done.call(made), mission.words.get("steps", {}).get("order", {}))
		if asks and key in needs and order.get(key) == null:
			asks = false
			var chip: Node = _all.get_child(-1).get_child(-1)
			if chip is Button:
				(func() -> void:
					if is_instance_valid(chip) and chip.is_inside_tree():
						chip.pressed.emit()).call_deferred()
	# Vehicles go straight across country unless an order names a way.
	var who := "groups.%s" % order.order if order.get("order") is String else _id
	if order.get("place") is String and str(order.get("do")) in ["move", "withdraw"] and mission.part_of(who) == "groups" and window.quick.drives(who):
		var to: PackedVector2Array = desk.points_of("places." + order.place)
		if not to.is_empty() and desk.map_data.is_point(mission.entry(who).get("at")) and not desk.road_way(desk.map_data.point(mission.entry(who).at), to[-1]).is_empty():
			_all.add_child(parts.button(say("order.take_road"), func() -> void:
				mission._as_one(say("do.order"), func() -> void:
					var made: Dictionary = window.quick.along_road(who, order)
					if not made.is_empty():
						done.call(made)), "", say("order.take_road_tip")))


func _place(e: Dictionary) -> void:
	_heading(say("one.route" if e.has("path") else "one.area"))
	_name(e)
	if e.has("path"):
		_all.add_child(parts.pair(say("one.length"), look.label(say("one.length_is", {"long": roundi(desk.map_data.length_of(desk.points_of(_id))), "count": desk.points_of(_id).size()}), 14, look.INK)))
		var takes: VBoxContainer = look.column(2)
		for drive in [false, true]:
			takes.add_child(look.label(desk.time_for(desk.map_data.length_of(desk.points_of(_id)), drive), 14, look.INK))
		_all.add_child(parts.pair(say("one.takes"), takes))
	else:
		var r: float = desk.map_data.width_of("places", e) * 0.5
		var both: HBoxContainer = look.row(8)
		both.add_child(window._details._slider(r, 5, 200, 5, func(now: float) -> void: _change({"radius": now})))
		both.add_child(parts.number(r, 1, 1000, 1, func(now: float) -> void: _change({"radius": now})))
		_all.add_child(parts.pair(say("area.radius"), both, "m"))
		if desk.map_data.is_point(e.get("at")):
			window._details.how_it_lies(_all, desk.map_data.point(e.at))
		_moves(e)
		_heard_here()
	_note(e)
	_happens()
	_buttons()


## The sounds that come from this area.
func _heard_here() -> void:
	var made: VBoxContainer = look.column(4)
	var sheet: Control = window._mission_sheet
	for id: String in sheet.sounds_at(mission.name_of(_id)).slice(0, HAPPENS):
		var row: HBoxContainer = look.row(4)
		row.add_child(sheet.around.listen_button(id, false))
		var open: Button = parts.button(mission.title(id), window.choose_thing.bind(id))
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.clip_text = true
		row.add_child(open)
		made.add_child(row)
	made.add_child(parts.button(say("around.here"), window.place_here.put_sound.bind(Vector2.ZERO, _id), "sound", say("around.here_tip")))
	_tall(say("around.tab"), made)


## An area lies still, goes with somebody, or is where a group last saw an enemy.
func _moves(e: Dictionary) -> void:
	var some := [["", say("area.stays"), ""]]
	some.append_array(mission.options("group").map(func(o: Array) -> Array: return [["around", o[0]], o[1], "", say("area.goes_with")]))
	some.append_array(mission.ids("people").filter(func(id: String) -> bool: return mission._yes(mission.entry(id).get("soldier"))).map(func(id: String) -> Array: return [["around", mission.name_of(id)], mission.title(id), "", say("area.goes_with")]))
	some.append_array(mission.options("group").map(func(o: Array) -> Array: return [["seen_by", o[0]], say("area.seen_by", {"who": o[1]}), "", say("area.contact")]))
	var shown := say("area.stays")
	if e.get("around") is String:
		shown = say("area.with", {"who": mission.shown("who", e.around)})
	elif e.get("seen_by") is String:
		shown = say("area.seen_by", {"who": mission.shown("group", e.seen_by)})
	var still: bool = not e.has("around") and not e.has("seen_by")
	_choose(say("area.where"), shown, still, some, func(now: Variant) -> void:
		if now is Array:
			_change({"around": null, "seen_by": null, "at": null, now[0]: now[1]})
		elif not still:
			var with: Variant = e.get("around", e.get("seen_by"))
			var at: Variant = mission.stands("groups." + str(with))
			if at == null and mission.group_with(str(with)) != "":
				at = mission.stands(mission.group_with(str(with)))
			if at == null:
				at = window.view.centre
			_change({"around": null, "seen_by": null, "at": [roundi(at.x), roundi(at.y)]}))
	if not still:
		_all.add_child(look.paragraph(say("area.moves_about"), 5, 13, look.FAINT))


## Each trigger that names it, as one sentence. A click opens it.
func _happens() -> void:
	var seen := {}
	for one in mission.used_by(_id):
		if mission.part_of(one.id) in ["events", "own_steps"]:
			seen[one.id] = one.spot
	_all.add_child(look.gap(4))
	_heading(say("group.happens"))
	if seen.is_empty():
		_all.add_child(look.paragraph(say("group.nothing_happens"), 3, 13, look.FAINT))
	for id in seen.keys().slice(0, HAPPENS):
		_all.add_child(trigger_row(id, seen[id]))
	if seen.size() > HAPPENS:
		_all.add_child(look.label(say("group.more", {"count": seen.size() - HAPPENS}), 13, look.FAINT))
	var goals: Array = mission.used_by(_id).map(func(one: Dictionary) -> String: return one.id).filter(func(one: String) -> bool: return mission.part_of(one) == "goals")
	if not goals.is_empty():
		_heading(say("goal.with_it"))
		for goal in goals.slice(0, HAPPENS):
			var to: Button = parts.button(mission.title(goal), window.choose_thing.bind(goal))
			to.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_all.add_child(to)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	if window.quick.can_happen(_id):
		row.add_child(parts.button(say("group.when"), func() -> void: window.quick.when_this(_all.get_global_rect()), "plus", "T"))
	if window.quick.can_be_goal(_id):
		row.add_child(parts.button(say("group.goal"), func() -> void: window.quick.ask_goal(_all.get_global_rect(), _id), "plus", "G"))
	if mission.part_of(_id) == "goals":
		row.add_child(parts.button(say("goal.next"), func() -> void: window.quick.ask_goal_after(_id, _all.get_global_rect()), "plus", "G"))
	_all.add_child(row)


## A trigger in two lines, which a click opens at the step that `spot` is in.
func trigger_row(id: String, spot: String) -> Control:
	var row := PanelContainer.new()
	var usual: StyleBoxFlat = look.box(Color.TRANSPARENT, 4, 3)
	var lit: StyleBoxFlat = look.box(Color(1, 1, 1, 0.06), 4, 3)
	row.add_theme_stylebox_override("panel", usual)
	var words: VBoxContainer = look.column(0)
	row.add_child(words)
	words.add_child(look.paragraph(mission.title(id), 1, 14, look.INK, 560))
	words.add_child(window.leads.told(id, 13))
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.mouse_entered.connect(func() -> void: row.add_theme_stylebox_override("panel", lit))
	row.mouse_exited.connect(func() -> void: row.add_theme_stylebox_override("panel", usual))
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			window.choose_thing.call_deferred(id, window._step_of(spot)))
	return row


func _buttons() -> void:
	_all.add_child(look.gap(4))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	row.add_child(parts.button(say("menu.duplicate"), window.duplicate_chosen, "", "Ctrl+D"))
	if desk.can_turn():
		row.add_child(parts.button(say("menu.turn"), window.turn_by_key.bind(false), "", "R"))
	row.add_child(parts.button("", window.remove_chosen, "trash", say("menu.remove")))
	if window.same_for.can(desk.chosen):
		row.add_child(parts.button(say("same_for.open"), window.same_for.open, "", say("same_for.tip")))
	_all.add_child(row)


# --- Triggers ------------------------------------------------------------------------------------

func _about_triggers() -> void:
	_heading(say("triggers.all"))
	_all.add_child(look.paragraph(say("triggers.about"), 8, 13, look.SOFT))
	_all.add_child(look.gap(4))
	_heading(say("stage.all"))
	_all.add_child(look.paragraph(say("stage.about"), 6, 13, look.FAINT))
	var all: Array = mission.stages()
	for i in mini(all.size(), 40):
		var row: HBoxContainer = look.row(4)
		row.add_child(parts.field(mission.readable(all[i]), func(text: String) -> void:
			if text.strip_edges() != "" and text != mission.readable(all[i]):
				mission.rename_stage(all[i], text), "", 40))
		var up: Button = parts.button("", func() -> void:
			var now := all.duplicate()
			now.insert(i - 1, now.pop_at(i))
			mission.set_stages(now), "up", say("menu.up"))
		up.disabled = i == 0
		row.add_child(up)
		var users: Array = mission.uses_stage(all[i])
		row.add_child(parts.button("", func() -> void:
			if users.is_empty():
				mission.set_stages(all.filter(func(n: String) -> bool: return n != all[i]))
			else:
				desk.tell(say("stage.in_use", {"by": ", ".join(users.slice(0, 4).map(mission.title))})), "cross", say("menu.remove")))
		_all.add_child(row)
	_all.add_child(parts.button(say("stage.add"), func() -> void:
		window.ask_for_text(say("stage.ask"), "", say("ok"), func(text: String) -> void:
			var base: String = mission.as_name(text, "stage")
			var name := base
			var i := 2
			while name in mission.stages():
				name = "%s_%d" % [base, i]
				i += 1
			mission.set_stages(mission.stages() + [name])), "plus"))


func _trigger(e: Dictionary) -> void:
	var own: bool = mission.part_of(_id) == "own_steps"
	_heading(say("one.own_step" if own else "one.trigger"))
	_name(e)
	_all.add_child(parts.pair(say("trigger.folder"), _short_field(e, "folder")))
	if own:
		_blanks(e)
	else:
		var again: bool = e.get("repeat") is Dictionary
		_tall(say("trigger.runs"), parts.choice([[false, say("trigger.once")], [true, say("trigger.again")]], again, func(on: bool) -> void: _change({"repeat": {"rest": "1:00"} if on else null})))
		if again:
			var repeat: Dictionary = e.repeat
			_blank(say("trigger.rest"), "time", repeat.get("rest"), func(now: Variant) -> void: _change({"repeat": _with(repeat, "rest", now)}), false)
			_blank(say("trigger.most"), "number", repeat.get("most"), func(now: Variant) -> void: _change({"repeat": _with(repeat, "most", now)}), true, say("trigger.no_limit"))
		_blank(say("trigger.stays_true"), "time", e.get("stays_true"), func(now: Variant) -> void: _change({"stays_true": now}), true, say("trigger.at_once"))
		_tall(say("trigger.listens"), parts.choice([[false, say("trigger.from_start")], [true, say("trigger.off")]], mission._yes(e.get("off")), func(on: bool) -> void: _change({"off": true if on else null})))
		if not mission.options("stage").is_empty():
			_blank(say("trigger.stage"), "stage", e.get("stage"), func(now: Variant) -> void: _change({"stage": now}), true, say("trigger.any_stage"))
	_note(e)
	window.leads.fill(_id, _all)
	_all.add_child(look.gap(4))
	_buttons()


func _short_field(e: Dictionary, key: String) -> LineEdit:
	var made: LineEdit = parts.field(str(e.get(key, "")), func(text: String) -> void: _change({key: text.strip_edges() if text.strip_edges() != "" else null}), "", 48)
	made.custom_minimum_size.x = ROOM
	made.size_flags_horizontal = Control.SIZE_SHRINK_END
	return made


static func _with(what: Dictionary, key: String, value: Variant) -> Dictionary:
	var made := what.duplicate(true)
	if value == null:
		made.erase(key)
	else:
		made[key] = value
	return made


## What has to be said when this own step is used.
func _blanks(e: Dictionary) -> void:
	var blanks: Dictionary = e.blanks if e.get("blanks") is Dictionary else {}
	var made: VBoxContainer = look.column(4)
	for n in blanks:
		var row: HBoxContainer = look.row(4)
		row.add_child(parts.field(str(n), func(text: String) -> void: _rename_blank(str(n), text), "", 30))
		row.add_child(parts.chooser(["group", "place", "path", "person", "side", "seat", "goal", "talk", "number", "time", "text", "yes_no"].map(func(k: String) -> Array: return [k, say("blank_kind." + k)]), blanks[n], func(now: String) -> void: _change({"blanks": _with(blanks, n, now)})))
		row.add_child(parts.button("", func() -> void: _change({"blanks": _with(blanks, n, null)}), "cross", say("menu.remove")))
		made.add_child(row)
	made.add_child(parts.button(say("own.add_blank"), func() -> void:
		var i := 1
		while blanks.has("blank_%d" % i):
			i += 1
		_change({"blanks": _with(blanks, "blank_%d" % i, "group")}), "plus"))
	_tall(say("own.blanks"), made)


# Its steps name it with a $ or in a sum, and whoever uses the step names it as a field. All of them change with it.
func _rename_blank(from: String, text: String) -> void:
	var to := ""
	for c in text.strip_edges().to_lower().replace(" ", "_").left(30):
		to += c if c in "abcdefghijklmnopqrstuvwxyz0123456789_" else ""
	var e: Dictionary = mission.entry(_id)
	if to == "" or to[0] in "0123456789_" or e.blanks.has(to) or mission.all_of("values").has(to):
		window._details.fill()
		return
	var blanks := {}
	for n in e.blanks:
		blanks[to if n == from else n] = e.blanks[n]
	if desk.chosen_locked():
		desk.tell(say("hint.locked"))
		return
	var step: String = mission.name_of(_id)
	mission._as_one(say("do.change_one", {"what": mission.title(_id)}), func() -> void:
		mission.change(_id, {"blanks": blanks, "do": _renamed(e.get("do", []), from, to)})
		for part in ["events", "own_steps"]:
			for n in mission.all_of(part):
				var user: Variant = mission.entry("%s.%s" % [part, n])
				var now: Variant = _filled_as(user, step, from, to)
				if user != null and JSON.stringify(now) != JSON.stringify(user):
					mission.put("%s.%s" % [part, n], now))


static func _renamed(value: Variant, from: String, to: String) -> Variant:
	if value is Array:
		return value.map(func(one: Variant) -> Variant: return _renamed(one, from, to))
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _renamed(value[key], from, to)
		return out
	if value is String and value.begins_with("="):
		# Every second piece stands between quotes, so it is a text or a name.
		var pieces: PackedStringArray = value.split("\"")
		var name := RegEx.create_from_string("(?<![\\w.])%s(?!\\w|\\s*\\()" % from)
		for i in range(0, pieces.size(), 2):
			pieces[i] = name.sub(pieces[i], to, true)
		return "\"".join(pieces)
	return "$" + to if value is String and value == "$" + from else value


# The same with another name for one blank wherever this own step is used.
static func _filled_as(value: Variant, step: String, from: String, to: String) -> Variant:
	if value is Array:
		return value.map(func(one: Variant) -> Variant: return _filled_as(one, step, from, to))
	if value is Dictionary:
		var out := {}
		var uses: bool = value.get("use") is String and value.use == step
		for key in value:
			out[to if uses and key is String and key == from else key] = _filled_as(value[key], step, from, to)
		return out
	return value


# --- A step or a condition -----------------------------------------------------------------------

func _step(e: Dictionary, spot: String) -> void:
	var entry: Variant = mission.at_spot(e, spot)
	var part := "conditions" if is_condition(spot) else "steps"
	var turned := false
	if part == "conditions" and entry is Dictionary and entry.has("not") and not entry["not"] is Array:
		turned = true
		spot += ".not"
		entry = entry["not"]
	var word: String = tell.word_of(entry, part)
	if word == "":
		_heading(say("step.condition" if part == "conditions" else "step.step"))
		_all.add_child(look.paragraph(say("step.empty") if entry == null or entry is Dictionary and entry.is_empty() else tell.plain(tell.step(entry, "")), 4, 14, look.SOFT))
		return
	_heading(tell.title(word, part))
	var known: Dictionary = tell.about(word, part)
	if part == "conditions" and not word in tell.SEVERAL:
		_tall(say("step.asks"), parts.choice([[false, say("step.is_true")], [true, say("step.is_not")]], turned, func(on: bool) -> void:
			var at := spot.trim_suffix(".not") if turned else spot
			mission.put_in(_id, at, {"not": entry} if on else entry)))
		if mission.part_of(_id) in ["events", "own_steps"]:
			var either: Button = parts.button(say("step.or_else"), Callable(), "plus", say("step.or_else_tip"))
			either.pressed.connect(func() -> void: window._mission_sheet.add_or(spot.trim_suffix(".not") if turned else spot, either.get_global_rect()))
			_all.add_child(either)
	if part == "steps" and word == "order":
		var kinds: Dictionary = tell.fields("order", "steps")
		_field("order", "group", entry.get("order"), false, func(now: Variant) -> void: _put(spot, "order", now), known)
		_blank(blank.field_name("do"), "order", entry.get("do"), func(now: Variant) -> void: mission.put_in(_id, spot, order_for(entry, now)), false)
		_order_fields(entry, func(now: Dictionary) -> void: mission.put_in(_id, spot, now))
		var led_now: Variant = mission.entry("groups." + entry.order) if entry.get("order") is String else null
		if led_now is Dictionary and entry.get("do") is String and mission.leader(led_now) != "story":
			_all.add_child(look.paragraph(mission.does_what(led_now, entry), 5, 13, look.FAINT))
			if mission.leader(led_now) == "ai":
				var whom: String = "groups." + entry.order
				_all.add_child(parts.button(window._say("mend.triggers_lead", {"who": mission.title(whom)}), func() -> void: mission.change(whom, {"owner": "story"})))
		for key in ["and_wait", "give_up"]:
			if key == "and_wait" or mission._yes(entry.get("and_wait")):
				_field(key, kinds[key], entry.get(key), true, func(now: Variant) -> void: _put(spot, key, now), known)
	else:
		var kinds: Dictionary = tell.fields(word, part, entry)
		var needed: Array = tell.needed(word, part, entry)
		for key in kinds:
			if kinds[key] in ["steps", "condition", "conditions"] or not entry.has(key) and word == "end" and _is_idle(key, entry):
				continue
			_field(key, kinds[key], entry.get(key), not key in needed, func(now: Variant) -> void: _put(spot, key, now), known)
	if word == "enters" and entry.get("enters") is String:
		_how_near(entry.enters, entry.get("who"))
	if part == "steps" and word == "talk" and entry.get("talk") is String and mission.entry("talks." + entry.talk) is Dictionary:
		_spoken("talks." + entry.talk)
	if part == "steps" and word == "sound" and entry.get("sound") is String and mission.entry("sounds." + entry.sound) != null:
		var of: HBoxContainer = look.row(4)
		of.add_child(window._mission_sheet.around.listen_button("sounds." + entry.sound, false))
		var open: Button = parts.button(say("around.open", {"what": mission.title("sounds." + entry.sound)}), window.choose_thing.bind("sounds." + entry.sound))
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.clip_text = true
		of.add_child(open)
		_all.add_child(of)
	# An ending of one's own says the same wherever it is used. Its words can be written where it is chosen.
	if part == "steps" and word == "end" and entry.get("end") is String and mission.entry("endings." + entry.end) is Dictionary:
		var ending: String = "endings." + entry.end
		var said: Variant = mission.entry(ending).get("text")
		_tall(say("ending.text"), parts.area(mission.read(said) if said is String else "", func(text: String) -> void: mission.change(ending, {"text": text if text != "" else null}), say("ending.text_hint"), 600))
	if part == "steps":
		_all.add_child(look.gap(2))
		_all.add_child(parts.note(str(entry.get("note", "")), func(text: String) -> void: _put(spot, "note", text if text != "" else null), say("one.note"), 200))
	_all.add_child(look.gap(4))
	_heading(say("step.means"))
	_all.add_child(look.paragraph(window.means(str(known.get("says", ""))), 10, 13, look.SOFT))
	if part == "steps":
		_on_the_radio(entry, word)
	_wrong = look.column(4)
	_all.add_child(_wrong)
	_wrong_at = spot
	show_problems()


# What players notice of a step that steers their radio: those who let the mission have it, and those who keep their own music.
func _on_the_radio(entry: Dictionary, word: String) -> void:
	var yes := ""
	var no := "nothing"
	match word:
		"music":
			yes = {"none": "silence", "radio": "own"}.get(entry.get("music"), "plays")
			no = "own"
		"next_track":
			yes = "next"
		"music_loudness":
			yes = "loudness"
		"radio_widget":
			yes = {"hidden": "hidden", "locked": "locked"}.get(entry.get("radio_widget"), "shown")
	if yes == "":
		return
	for one in [["with_yes", yes], ["with_no", no]]:
		var both: VBoxContainer = look.column(0)
		both.add_child(look.label(say("radio." + one[0]), 13, look.INK))
		both.add_child(look.paragraph(say("radio.notice." + one[1]), 3, 13, look.SOFT))
		_all.add_child(both)


# Only a battle with players on both sides asks who has won, and an ending of one's own has its words already.
func _is_idle(key: String, step: Dictionary) -> bool:
	return key == "side" and mission.led_by_players().size() < 2 or key == "why" and step.get("end") is String and mission.all_of("endings").has(step.end) and not step.end in ["won", "lost"]


# An area that goes along with somebody isn't on the map to be pulled, so how far it reaches stands beside the condition.
func _how_near(area: String, who: Variant) -> void:
	var e: Variant = mission.entry("places." + area)
	if not e is Dictionary or not e.get("around") is String:
		return
	var id := "places." + area
	_all.add_child(parts.pair(say("step.how_near"), parts.number(desk.map_data.width_of("places", e) * 0.5, 1, 1000, 1, func(now: float) -> void: mission.change(id, {"radius": now})), "m"))
	var with: String = "groups." + e.around if mission.entry("groups." + e.around) != null else mission.group_with(e.around)
	if who is String and with != "" and mission.side_of(with) == who:
		_all.add_child(look.paragraph(say("step.others_only", {"who": desk.title_of(("people." if mission.entry("people." + e.around) != null else "groups.") + e.around)}), 4, 13, look.FAINT))


## What is said in the talk that the chosen step plays, to be written right there. How a line is spoken, what is looked at and
## the time for an answer are under Talks.
func _spoken(talk: String) -> void:
	var e: Dictionary = mission.entry(talk)
	var lines: Array = e.lines if e.get("lines") is Array else []
	var people: Array = window.quick.speakers()
	_all.add_child(look.gap(2))
	if not lines.is_empty():
		_all.add_child(look.label(say("talk.long", {"time": look.clock(window.leads.talk_seconds(e))}), 13, look.FAINT))
	for i in mini(lines.size(), MOST_LINES):
		var line: Dictionary = lines[i] if lines[i] is Dictionary else {}
		var spot := "lines.%d" % i
		var who: OptionButton = parts.chooser(people, line.get("who"), window.quick.set_speaker.bind(talk, spot))
		window.quick.keep_speaker(who)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_all.add_child(who)
		var text: TextEdit = parts.speech(mission.read(str(line.get("say", ""))), func(now: String) -> void: mission.put_in(talk, spot + ".say", now), _one_more_line.bind(talk, i), say("talk.says"))
		window._mission_sheet._sheets.keep_no_empty(text, talk, i)
		_all.add_child(text)
		if _after == [talk, i]:
			_after = []
			text.grab_focus.call_deferred()
	var ask: Variant = e.get("then_ask")
	if ask is Dictionary:
		_heading(say("ask.title"))
		var question: LineEdit = parts.field(mission.read(str(ask.get("text", ""))), func(now: String) -> void: mission.put_in(talk, "then_ask.text", now), say("ask.hint"), 300)
		_all.add_child(question)
		if _after == [talk, "question"]:
			_after = []
			question.grab_focus.call_deferred()
		var choices: Array = ask.choices if ask.get("choices") is Array else []
		for i in mini(choices.size(), 12):
			_answer(talk, i, choices[i] if choices[i] is Dictionary else {})
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	if lines.size() < MOST_LINES:
		row.add_child(parts.button(say("talk.add_line"), _one_more_line.bind(talk, lines.size() - 1), "plus"))
	if not ask is Dictionary:
		row.add_child(parts.button(say("ask.add"), func() -> void:
			_after = [talk, "question"]
			window.quick.ask_players(talk), "plus"))
	if not lines.is_empty():
		row.add_child(parts.button(say("listen.play"), func() -> void:
			window._let_go()
			window.listen.play(talk), "play", say("listen.tip")))
	row.add_child(parts.button(say("talk.open_it"), window.choose_thing.bind(talk)))
	_all.add_child(row)

const MOST_LINES := 12
var _after := []                    # [talk, line] that gets the keys once it is there


func _one_more_line(talk: String, i: int) -> void:
	if window.quick.next_line(talk, i):
		_after = [talk, i + 1]


## An answer, and the way to what follows from it.
func _answer(talk: String, i: int, choice: Dictionary) -> void:
	var row: HBoxContainer = look.row(6)
	var text: LineEdit = parts.field(mission.read(str(choice.get("say", ""))), func(now: String) -> void: mission.put_in(talk, "then_ask.choices.%d.say" % i, now), say("ask.answer"), 200)
	row.add_child(text)
	var after: Array = window.quick.after_answer(talk, i)
	var then: Button = parts.button(say("ask.then") if after.is_empty() else "→", Callable(), "plus" if after.is_empty() else "", say("ask.then_tip") if after.is_empty() else mission.title(after[0]))
	then.pressed.connect(func() -> void:
		window._let_go()
		if after.is_empty():
			window.quick.when_answered(talk, i, then.get_global_rect())
		else:
			window.choose_thing(after[0]))
	row.add_child(then)
	_all.add_child(row)


## The mission is checked a moment after a change, so this is filled again then.
func show_problems() -> void:
	if not is_instance_valid(_wrong):
		return
	parts.clear(_wrong)
	for f in window.found:
		if str(f.get("id", "")) == _id and window._step_of(str(f.get("spot", ""))) == _wrong_at:
			_wrong.add_child(look.paragraph(f.text, 5, 13, look.THEIRS if f.level == "error" else look.WARN))
			var ways: Control = window.mend.buttons(f)
			if ways != null:
				_wrong.add_child(ways)

var _wrong: Control
var _wrong_at := ""


static func is_condition(spot: String) -> bool:
	for key in spot.split("."):
		if key in ["when", "wait_until", "expect", "if", "while", "all", "any", "not"] and (key != "all" or true):
			return true
	return false


func _put(spot: String, key: String, value: Variant) -> void:
	mission.put_in(_id, spot + "." + key, value)


## One setting, made from its kind in the word list.
func _field(key: String, kind: String, value: Variant, can_go: bool, done: Callable, known: Dictionary) -> void:
	var text: String = blank.field_name(key)
	var usual: Variant = known.get("usual", {}).get(key) if known.get("usual") is Dictionary else null
	if kind == "yes_no" and not value is String:
		var by_itself: bool = usual is bool and usual                  # what it is when nothing is said
		var may_be_left: bool = can_go and not key in known.get("one_of", [])
		_yes_no(text, mission._yes(value) if value != null else by_itself, func(on: bool) -> void: done.call(null if on == by_itself and may_be_left else on), "on" if key == "on" else "yes", "off" if key == "on" else "no")
		return
	if kind.contains("|") and kind.split("|").size() <= 3:
		var says: Variant = known.get("shown", {}).get(key) if known.get("shown") is Dictionary else null
		var choices := Array(kind.split("|")).map(func(one: String) -> Array: return [one, mission.shown("", one) if not says is Dictionary or str(says.get(one, "")) == "" else str(says[one]).strip_edges()])
		_tall(text, parts.choice(choices, value if value != null else usual, func(now: String) -> void: done.call(null if can_go and parts.same(now, usual) else now)))
		return
	_blank(text, kind, value, done, can_go, "" if not can_go else (tell.value_text(kind, usual) if usual != null else say("blank.left_out")), window.blanks_for(kind, key, known), key)


# --- People, goals, values, talks ----------------------------------------------------------------

func _person(e: Dictionary) -> void:
	_heading(say("one.person"))
	_name(e)
	_tall(say("one.side"), parts.choice(window.side_choices(), e.get("side"), func(now: String) -> void: _change({"side": now})))
	var with: String = mission.group_with(mission.name_of(_id))
	var person: String = mission.name_of(_id)
	_blank(say("person.with"), "group", mission.name_of(with) if with != "" else null, func(now: Variant) -> void: _into(person, now), true, say("group.nobody_with"))
	if with == "" and mission.side_of(_id) != "":
		_all.add_child(parts.button(say("person.put"), window.place_here.put_person.bind(_id), "plus"))
	if mission._yes(e.get("soldier")) or e.has("class"):
		# A person is one man, so a vehicle can't be one, nor a unit whose first man never comes alone.
		var units: Dictionary = mission.all_units()
		_choose(say("person.class"), mission.shown("unit", e["class"]) if e.get("class") is String else say("person.any_man"), not e.has("class"),
			[[null, say("person.any_man"), ""]] + mission.options("unit").filter(func(o: Array) -> bool: return not units[o[0]].get("vehicle", false) and not units[o[0]].get("pair", false)),
			func(now: Variant) -> void: _change({"class": now}))
	var about: Variant = mission.words.get("parts", {}).get("people", {}).get("fields", {})
	for key in about if about is Dictionary else {}:
		var field: Dictionary = about[key]
		if key in ["name", "side", "soldier", "class", "voice", "talking", "noise", "noise_pitch", "picture"] or field.get("soon", false):
			continue
		_field(key, str(field.get("kind", "text")), e.get(key), true, func(now: Variant) -> void: _change({key: now}), {"usual": {key: field.usual}} if field.has("usual") else {})
	window._mission_sheet.talking.for_person(self, person)
	_face(e, say("person.picture"))
	_note(e)
	_happens()
	_buttons()


## A face from the pack, for a person or a role.
func _face(e: Dictionary, text: String) -> void:
	var sheet: Control = window._mission_sheet
	var made: HBoxContainer = look.row(8)
	if e.get("picture") is String:
		made.add_child(sheet.media.face(e.picture))
	var pick: Button = parts.button(look.plain(e.picture.get_file(), 48) if e.get("picture") is String else say("person.no_picture"), Callable())
	pick.clip_text = true
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pick.pressed.connect(func() -> void: sheet.media.choose(pick.get_global_rect(), "png", e.get("picture"), func(now: Variant) -> void: _change({"picture": now})))
	made.add_child(pick)
	_pair(text, made)


func _music(e: Dictionary) -> void:
	var sheet: Control = window._mission_sheet
	_heading(say("one.music"))
	_short_name()
	sheet.media.tab("music").panel(self, e)
	_note(e)
	_happens()
	_buttons()


const REACH := 200.0

## What the world sounds like: its files, where it is heard, how often and when.
func _sound(e: Dictionary) -> void:
	var media: Control = window._mission_sheet.media
	var around: RefCounted = media.tab("around")
	_heading(say("one.sound"))
	_short_name()
	var id := _id
	_all.add_child(around.listen_button(id, true))
	_sound_files(e, media, around)
	_sound_kind(e, around)
	var whole: Dictionary = around.whole(e)
	var when: VBoxContainer = look.column(2)
	var now: Array = media.moments_of(e)
	for moment in ["briefing", "battle"] + mission.options("ending").slice(0, 12).map(func(o: Array) -> String: return o[0]):
		when.add_child(parts.check(media.moment_name(moment), moment in now, func(on: bool) -> void:
			var all: Array = now.duplicate()
			all.erase(moment)
			if on:
				all.append(moment)
			_change({"for": null if all.is_empty() else (all[0] if all.size() == 1 else all)})))
	_tall(say("music.begins"), when)
	var by: Button = parts.button(say("around.by_trigger"), Callable(), "plus", say("around.by_trigger_tip"))
	by.pressed.connect(func() -> void: around.play_when(id, by.get_global_rect()))
	_all.add_child(by)
	_all.add_child(look.gap(2))
	var again: Variant = e.get("repeat")
	var often: String = "some" if (again is float or again is int) and again > 1 else ("always" if mission._yes(again) else "once")
	_tall(say("around.plays"), parts.choice([["once", say("around.once")], ["some", say("around.several")], ["always", say("around.always")]], often, func(now: String) -> void:
		_change({"repeat": {"once": null, "some": 3, "always": true}[now]} if now != "once" else {"repeat": null, "pause": null, "pause_up_to": null})))
	if often == "some":
		_all.add_child(parts.pair(say("around.how_many"), parts.number(float(again), 2, int(mission.words.limits.get("sound_times", 100)), 1, func(now: float) -> void: _change({"repeat": int(now)}))))
	if often != "once" or around.files_of(e).size() > 1 and not mission._yes(whole.get("one")):
		_blank(say("around.pause"), "time", e.get("pause"), func(now: Variant) -> void: _change({"pause": now, "pause_up_to": null} if now == null or _shorter(e.get("pause_up_to"), now) else {"pause": now}), true, say("around.no_pause"))
		if e.get("pause") is String or e.has("pause_up_to"):
			_blank(say("around.pause_up_to"), "time", e.get("pause_up_to"), func(now: Variant) -> void:
				if _shorter(now, e.get("pause")):
					desk.tell(say("around.too_short"))
				else:
					_change({"pause_up_to": now}), true, say("around.same_pause"))
	_all.add_child(look.gap(2))
	_blank(say("around.where"), "place", e.get("at"), func(now: Variant) -> void: _change({"at": now} if now != null else {"at": null, "reach": null}), true, say("around.everywhere"))
	if e.get("at") is String:
		var reach: Dictionary = mission.words.parts.sounds.fields.reach
		_all.add_child(parts.pair(say("around.reach"), parts.number(_number_or(whole.get("reach"), REACH), reach.least, reach.most, 1, func(now: float) -> void: _change({"reach": int(now) if now != around.usual(e, "reach", REACH) else null})), "m"))
		_all.add_child(look.paragraph(say("around.about_reach"), 4, 13, look.FAINT))
	_all.add_child(parts.pair(say("music.loudness"), parts.number(_number_or(whole.get("loudness"), 100.0), 1, 100, 1, func(now: float) -> void: _change({"loudness": int(now) if now != around.usual(e, "loudness", 100.0) else null})), "%"))
	if whole.has("vary"):
		var vary: Dictionary = mission.words.parts.sounds.fields.vary
		_all.add_child(parts.pair(say("around.vary"), parts.number(_number_or(whole.vary, 0.0), vary.least, vary.most, 1, func(now: float) -> void: _change({"vary": int(now) if now != around.usual(e, "vary", 0.0) else null})), "%"))
	_note(e)
	_happens()
	_buttons()


# What sort of sound it is. That brings its files into the shape that all of this kind have.
func _sound_kind(e: Dictionary, around: RefCounted) -> void:
	var id := _id
	var none := say("around.no_kind")
	var known: bool = mission.words.sound_kinds.of.has(e.get("kind"))
	_choose(say("around.kind"), mission.shown("sound_kind", e.kind) if known else none, not known, [[null, none, ""]] + mission.options("sound_kind"), func(now: Variant) -> void:
		around.set_kind(id, now))
	_all.add_child(look.paragraph(say("around.about_kind"), 5, 13, look.FAINT))
	if known and window.files.is_mine():
		var again: Button = parts.button(say("around.even"), func() -> void: around.fit(id, "", true), "", say("around.even_tip"))
		again.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_all.add_child(again)


# One row for each file: listen, take another one, sooner or later, out.
func _sound_files(e: Dictionary, media: Control, around: RefCounted) -> void:
	var some: Array = around.files_of(e)
	var made: VBoxContainer = look.column(4)
	var id := _id
	var put := func(all: Array) -> void:
		_change(around.as_files(all))
		around.fit.call_deferred(id)
	for i in some.size():
		var row: HBoxContainer = look.row(4)
		row.add_child(media.play_button(some[i], e.get("loudness", 100)))
		var pick: Button = parts.button(media.called(some[i]), Callable())
		pick.clip_text = true
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.tooltip_text = some[i].get_file()
		pick.pressed.connect(func() -> void: media.choose(pick.get_global_rect(), "sound", some[i], func(now: Variant) -> void:
			if now is String:
				var all := some.duplicate()
				all[i] = now
				put.call(all), false))
		row.add_child(pick)
		if some.size() > 1:
			var up: Button = parts.button("", func() -> void:
				var all := some.duplicate()
				all.insert(i - 1, all.pop_at(i))
				put.call(all), "up", say("around.sooner"))
			up.disabled = i == 0
			row.add_child(up)
			row.add_child(parts.button("", func() -> void:
				var all := some.duplicate()
				all.remove_at(i)
				put.call(all), "cross", say("around.take_out")))
		made.add_child(row)
	if some.size() < int(mission.words.limits.get("files_in_sound", 12)):
		var add: Button = parts.button(say("around.add_file") if not some.is_empty() else say("around.first_file"), Callable(), "plus")
		add.pressed.connect(func() -> void: media.choose(add.get_global_rect(), "sound", null, func(now: Variant) -> void:
			if now is String:
				put.call(some + [now])))
		made.add_child(add)
	_tall(say("around.its_files") if some.size() > 1 else say("music.file"), made)
	if some.size() > 1:
		var how: String = "one" if mission._yes(around.whole(e).get("one")) else ("mixed" if mission._yes(e.get("shuffle")) else "in_turn")
		_tall(say("around.which"), parts.choice(["one", "in_turn", "mixed"].map(func(o: String) -> Array: return [o, say("around." + o)]), how, func(now: String) -> void:
			_change({"one": (null if e.has("kind") else true) if now == "one" else (false if now == "in_turn" and e.has("kind") else null), "shuffle": true if now == "mixed" else null})))


static func _number_or(value: Variant, otherwise: float) -> float:
	return float(value) if value is float or value is int else otherwise


# Whether the first time is shorter than the second. Both can be missing.
func _shorter(a: Variant, b: Variant) -> bool:
	return a is String and b is String and int(a.get_slice(":", 0)) * 60 + int(a.get_slice(":", 1)) < int(b.get_slice(":", 0)) * 60 + int(b.get_slice(":", 1))


func _into(person: String, group: Variant) -> void:
	var before: String = mission.group_with(person)
	mission._as_one(say("do.change_one", {"what": mission.title(_id)}), func() -> void:
		if before != "":
			var others: Array = mission.entry(before).people.duplicate()
			others.erase(person)
			mission.change(before, {"people": others if not others.is_empty() else null})
		if group is String:
			var now: Variant = mission.entry("groups." + group)
			if now != null:
				mission.change("groups." + group, {"people": (now.people if now.get("people") is Array else []) + [person]})
				mission.change("people." + person, {"soldier": true}))


func _goal(e: Dictionary) -> void:
	_heading(say("one.goal"))
	_name(e, "text")
	var goals: Dictionary = mission.words.get("goals", {})
	var word: Variant = e.get("do")
	var pick: OptionButton = parts.chooser(goals.keys().map(func(k: String) -> Array: return [k, say("goal.story_decides") if k == "story" else str(goals[k].get("menu", mission.readable(k)))]), word, func(now: String) -> void:
		var fields := {"do": now}
		var old: Dictionary = tell.fields(str(word), "goals")
		var new: Dictionary = tell.fields(now, "goals")
		for key in old:
			if not new.has(key):
				fields[key] = null
		_change_goal(e, fields))
	_pair(say("goal.kind"), pick)
	if word is String and goals.has(word):
		var known: Dictionary = goals[word]
		var kinds: Dictionary = tell.fields(word, "goals")
		for key in kinds:
			if key != word:
				_field(key, kinds[key], e.get(key), known.get("may", {}).has(key), func(now: Variant) -> void: _change_goal(e, {key: now}), known)
	if word is String and word == "keep_alive" and not mission._yes(e.get("optional")):
		_all.add_child(look.paragraph(say("goal.death_loses"), 3, 13, look.FAINT))
	if mission.led_by_players().size() > 1:
		_tall(say("goal.side"), parts.choice(mission.led_by_players().map(func(n: String) -> Array: return [n, mission.title("sides." + n)]), e.get("side"), func(now: String) -> void: _change({"side": now})))
		for other in mission.led_by_players():
			if e.get("side") is String and other != e.side and not mission.ids("goals").any(func(id: String) -> bool: return _same_goal(e, mission.entry(id), other)):
				_all.add_child(parts.button(say("goal.for_other", {"side": mission.title("sides." + other)}), func() -> void:
					var made: Dictionary = e.duplicate(true)
					made["side"] = other
					var id: String = mission.add("goals", made, mission.read(str(e.get("text", ""))))
					if id != "":
						desk.choose([id]), "plus"))
	_blank(say("talk.heard_by"), "hearer", e.get("heard_by"), func(now: Variant) -> void: _change({"heard_by": now if not parts.same(now, "everyone") else null}), true, say("goal.whole_side"))
	_tall(say("goal.needed"), parts.choice([["yes", say("yes")]] + ([["once", say("goal.once_open")]] if mission._yes(e.get("waits")) or mission._yes(e.get("once_open")) else []) + [["no", say("no")]],
		"no" if mission._yes(e.get("optional")) else ("once" if mission._yes(e.get("once_open")) else "yes"), func(how: String) -> void: _change({"optional": true if how == "no" else null, "once_open": true if how == "once" else null})))
	_tall(say("goal.opens"), parts.choice([[false, say("goal.at_start" if not e.get("after") is String else "goal.at_once_after")], [true, say("goal.by_trigger")]], mission._yes(e.get("waits")), func(on: bool) -> void: _change({"waits": true} if on else {"waits": null, "once_open": null})))
	if mission._yes(e.get("waits")):
		_comes_when()
	if window.missions.is_there() and mission._yes(e.get("optional")):
		var kept: String = window.missions.kept_by(_id)
		if kept == "":
			_all.add_child(parts.button(say("goal.remember"), window.missions.remember_goal.bind(_id), "plus", say("goal.remember_tip")))
		else:
			_all.add_child(look.paragraph(say("goal.is_kept", {"what": mission.title("values." + kept)}), 3, 13, look.FAINT))
	_blank(say("goal.after"), "goal", e.get("after"), func(now: Variant) -> void: _change({"after": now}), true, say("goal.no_after"))
	_note(e)
	_happens()
	_buttons()


## Taking a place is no fight when its defenders run off at the start: [[goal, those who leave], ...].
func leavers() -> Array:
	var out := []
	for id in mission.ids("goals"):
		var goal: Dictionary = mission.entry(id)
		if goal.get("do") is String and goal["do"] == "take" and goal.get("place") is String:
			var some := _who_leaves("places." + goal.place)
			if not some.is_empty():
				out.append([id, some])
	return out


func _who_leaves(place: String) -> Array:
	return mission.ids("groups").filter(func(id: String) -> bool:
		var at: Variant = mission.stands(id)
		return at is Vector2 and mission.is_enemy(mission.side_of(id)) and mission.acts(mission.entry(id)) == "hunt" and not mission._yes(mission.entry(id).get("waits")) and desk.is_in_area(at, place))


## Those who would leave stay and defend.
func let_stay(some: Array) -> void:
	_act(some, "defend")


# A text that the editor wrote follows what the goal asks for. One that the maker wrote stays.
func _change_goal(e: Dictionary, fields: Dictionary) -> void:
	# A name that was still being written came in a moment ago, and `e` may be from before that.
	if not desk.chosen.is_empty() and mission.entry(desk.chosen[0]) is Dictionary:
		e = mission.entry(desk.chosen[0])
	var known: Dictionary = mission.words.get("goals", {})
	if e.get("do") is String and known.has(e["do"]) and e.get("text") is String and mission.read(e.text) == window.quick.text_for(e):
		var now := e.duplicate(true)
		for key in fields:
			if fields[key] == null:
				now.erase(key)
			else:
				now[key] = fields[key]
		fields = fields.merged({"text": window.quick.text_for(now)})
	_change(fields)


# The same task for another side: everything but whose it is and how it is worded.
func _same_goal(one: Dictionary, two: Dictionary, side: String) -> bool:
	if not mission.same_text(two.get("side"), side):
		return false
	return ["do", "place", "group", "person"].all(func(key: String) -> bool: return parts.same(one.get(key), two.get(key)))


func _value(e: Dictionary) -> void:
	_heading(say("one.value"))
	_short_name()
	var type: Variant = e.get("type")
	_tall(say("value.type"), parts.choice([["switch", say("value.switch")], ["number", say("value.number")], ["word", say("value.word")]], type, func(now: String) -> void:
		var first := [say("value.first_word"), say("value.second_word")]
		_change({"type": now, "start": {"switch": false, "number": 0, "word": first[0]}[now], "least": null, "most": null, "of": first if now == "word" else null})))
	if type is String and type == "switch":
		_yes_no(say("value.start"), mission._yes(e.get("start")), func(on: bool) -> void: _change({"start": on}), "on", "off")
	elif type is String and type == "number":
		_blank(say("value.start"), "number", e.get("start"), func(now: Variant) -> void: _change({"start": now}), false)
		_blank(say("value.least"), "number", e.get("least"), func(now: Variant) -> void: _change({"least": now}), true, say("trigger.no_limit"))
		_blank(say("value.most"), "number", e.get("most"), func(now: Variant) -> void: _change({"most": now}), true, say("trigger.no_limit"))
	else:
		_value_words(e)
	_note(e)
	_happens()
	_buttons()


## The words it can be, and the one it begins with.
func _value_words(e: Dictionary) -> void:
	var of: Array = e.of.filter(func(w: Variant) -> bool: return w is String) if e.get("of") is Array else []
	var made: VBoxContainer = look.column(4)
	for word in of.slice(0, 20):
		var row: HBoxContainer = look.row(4)
		var usual: bool = parts.same(e.get("start"), word)
		var first: Button = parts.button("", func() -> void: _change({"start": word}), "good" if usual else "open", say("value.starts_with"))
		first.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		first.get_meta("sign").colour = look.GOOD if usual else look.FAINT
		row.add_child(first)
		var text: Label = look.label(look.plain(word, 40), 14, look.INK)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(text)
		var gone: Button = parts.button("", func() -> void:
			var left := of.filter(func(w: String) -> bool: return w != word)
			_change({"of": left, "start": left[0] if usual else e.get("start")}), "cross", say("menu.remove"))
		gone.disabled = of.size() <= 1
		row.add_child(gone)
		made.add_child(row)
	made.add_child(parts.button(say("value.add_word"), func() -> void:
		window.ask_for_text(say("value.ask_word"), "", say("ok"), func(text: String) -> void:
			text = text.strip_edges().lstrip("=$").left(40)
			if text != "" and not text in of:
				_change({"of": of + [text], "start": e.start if e.get("start") in of else text})), "plus"))
	_tall(say("value.words"), made)


func _ending(e: Dictionary) -> void:
	_heading(say("one.ending"))
	_name(e, "title")
	var usual: bool = mission.name_of(_id) in ["won", "lost"]
	if not usual:
		_tall(say("ending.result"), parts.choice([["won", mission.readable(say("mission.won"))], ["lost", mission.readable(say("mission.lost"))]], e.get("result"), func(now: String) -> void: _change({"result": now})))
		if mission.led_by_players().size() > 1:
			_tall(say("ending.side"), parts.choice(mission.led_by_players().map(func(n: String) -> Array: return [n, mission.title("sides." + n)]), e.get("side"), func(now: String) -> void: _change({"side": now})))
	_tall(say("ending.text"), parts.area(mission.read(e.text) if e.get("text") is String else "", func(text: String) -> void: _change({"text": text if text != "" else null}), say("ending.text_hint"), 600, 5))
	var voice: HBoxContainer = look.row(8)
	voice.add_child(window._mission_sheet.media.voice_button(e.get("voice"), func(now: Variant) -> void:
		window._mission_sheet.media.tab("voices").chosen(now, e.get("text"), func() -> void: _change({"voice": now}))))
	voice.add_child(look.label(look.plain(e.voice.get_file(), 48) if e.get("voice") is String else say("talk.no_voice"), 14, look.SOFT))
	_tall(say("ending.voice"), voice)
	if not usual:
		_all.add_child(look.paragraph(say("ending.about"), 5, 13, look.FAINT))
		var leads: Button = parts.button(say("ending.leads"), Callable(), "plus")
		leads.pressed.connect(func() -> void: window.quick.ask_what_happens(leads.get_global_rect(), {"end": mission.name_of(_id)}))
		_all.add_child(leads)
	_note_free_buttons()


## What it takes: a goal, an ending or a trigger, and limits on top of that.
func _achievement(e: Dictionary) -> void:
	_heading(say("one.achievement"))
	_name(e, "title")
	_tall(say("achievement.about"), parts.area(mission.read(e.about) if e.get("about") is String else "", func(text: String) -> void: _change({"about": text if text != "" else null}), say("achievement.about_hint"), 200, 3))
	_yes_no(say("achievement.secret"), mission._yes(e.get("secret")), func(on: bool) -> void: _change({"secret": true if on else null}))
	_all.add_child(look.paragraph(say("achievement.secret_about"), 3, 13, look.FAINT))
	_heading(say("achievement.earned"))
	_blank(say("achievement.goal"), "goal", e.get("goal"), func(now: Variant) -> void: _change({"goal": now}), true, say("achievement.no_goal"))
	_blank(say("achievement.ending"), "ending", e.get("ending"), func(now: Variant) -> void: _change({"ending": now}), true, say("achievement.no_ending"))
	if not e.has("goal") and not e.has("ending"):
		_all.add_child(look.paragraph(say("achievement.only_trigger"), 3, 13, look.FAINT))
	var leads: Button = parts.button(say("achievement.leads"), Callable(), "plus")
	leads.pressed.connect(func() -> void: window.quick.ask_what_happens(leads.get_global_rect(), {"award": mission.name_of(_id)}))
	_all.add_child(leads)
	_heading(say("achievement.only_if"))
	_blank(say("achievement.within"), "time", e.get("within"), func(now: Variant) -> void: _change({"within": now}), true, say("achievement.any_time"))
	_blank(say("achievement.lost_at_most"), "number", e.get("lost_at_most"), func(now: Variant) -> void: _change({"lost_at_most": now}), true, say("achievement.any_losses"))
	_tall(say("achievement.level"), parts.choice([[null, say("achievement.any_level")]] + ["normal", "hard"].map(func(l: String) -> Array: return [l, mission.level_name(l)]), e.get("level") if not parts.same(e.get("level"), "easy") else null, func(now: Variant) -> void: _change({"level": now})))
	_note_free_buttons()


func _talk(e: Dictionary) -> void:
	_heading(say("one.talk"))
	_short_name()
	_tall(say("talk.kind"), parts.choice([["story", say("talk.story")], ["battle", say("talk.battle")], ["chatter", say("talk.chatter")]], e.get("kind"), func(now: String) -> void: _change({"kind": now})))
	_all.add_child(look.paragraph(say("talk.about_kind"), 6, 13, look.FAINT))
	_blank(say("talk.heard_by"), "hearer", e.get("heard_by"), func(now: Variant) -> void: _change({"heard_by": now}), true, say("talk.everyone"))
	_note(e)
	_happens()
	_buttons()


# --- Roles, posts, unit types --------------------------------------------------------------------

## For a group: it can be there only after a certain answer of a player.
func _only_after(e: Dictionary) -> void:
	for one in mission.choices_and_level():
		var picked: Array = mission.picked_for(e, one.value)
		var all := [[[], say("group.always"), ""]]
		for word in one.of:
			all.append([[str(word)], mission._called(one.of[word], str(word)), "", ""])
		if one.value == "difficulty":
			for some in [["easy", "normal"], ["normal", "hard"]]:
				all.append([some, ", ".join(some.map(mission.level_name)), "", ""])
		var shown := say("group.always") if picked.is_empty() else ", ".join(picked.map(func(word: Variant) -> String: return mission._called(one.of.get(word), str(word))))
		_choose(one.name if one.value == "difficulty" else say("group.only_if", {"what": one.name}), shown, picked.is_empty(), all, func(some: Array) -> void: mission.set_picked_for(_id, one.value, some))


func _seat(e: Dictionary) -> void:
	_heading(say("one.seat"))
	_name(e)
	var sides: Array = mission.all_of("sides").keys()
	var side: Variant = e.get("side")
	var above: bool = mission.is_above(_id)
	_tall(say("one.side"), parts.choice(sides.map(func(n: String) -> Array: return [n, mission.title("sides." + n)]) + [["", say("seat.above")]], "" if above else side, func(now: String) -> void:
		var told: String = mission.role_to(_id, now)
		if told != "":
			window.toast(told, 8.0)))
	if above:
		_all.add_child(look.paragraph(say("seat.above_about"), 6, 13, look.FAINT))
	_all.add_child(parts.pair(say("seat.kind"), _short_field_of(e, "kind", 24, say("seat.kind_hint"))))
	_blank(say("seat.person"), "person", e.get("person"), func(now: Variant) -> void: _change({"person": now}), true, say("seat.no_person"))
	_face(e, say("seat.picture"))
	_eye_of_role(e, above)
	if above:
		_all.add_child(look.paragraph(say("seat.limits"), 5, 13, look.FAINT))
		return _note_free_buttons()
	var seats := [["", say("seat.empty_other")], ["ai", say("seat.empty_ai")], ["leave_out", say("seat.empty_out")]]
	for id in mission.ids("seats"):
		if id != _id and parts.same(mission.entry(id).get("side"), side):
			seats.append([mission.name_of(id), say("seat.empty_seat", {"who": mission.title(id)})])
	var empty: OptionButton = parts.chooser(seats, e.get("if_empty", ""), func(now: String) -> void: _change({"if_empty": now if now != "" else null}))
	empty.fit_to_longest_item = false      # its longest words are wider than the panel
	empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tall(say("seat.if_empty"), empty)
	_all.add_child(look.paragraph(say("seat.limits"), 5, 13, look.FAINT))
	_note_free_buttons()


func _short_field_of(e: Dictionary, key: String, most: int, hint_: String) -> LineEdit:
	var made: LineEdit = parts.field(mission.read(e[key]) if e.get(key) is String else "", func(text: String) -> void: _change({key: text.strip_edges() if text.strip_edges() != "" else null}), hint_, most)
	made.custom_minimum_size.x = ROOM
	made.size_flags_horizontal = Control.SIZE_SHRINK_END
	return made


# Roles, posts and unit types have no "note" in the file.
func _note_free_buttons() -> void:
	_happens()
	_buttons()


func _post(e: Dictionary) -> void:
	_heading(say("one.post"))
	_name(e)
	_all.add_child(look.paragraph(say("post.about"), 5, 13, look.FAINT))
	_tall(say("one.side"), parts.choice(window.side_choices(), e.get("side"), func(now: String) -> void: _change({"side": now})))
	var held: Array = e.held_by if e.get("held_by") is Array else []
	var post := _id
	var made: VBoxContainer = look.column(4)
	for i in mini(held.size(), 20):
		var row: HBoxContainer = look.row(4)
		var who: Button = blank.chip({"spot": "", "field": "", "kind": "person", "value": held[i]}, func(_c: Button) -> void:
			if held[i] is String and mission.entry("people." + held[i]) != null:
				window.choose_thing.call_deferred("people." + held[i]), 14)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.clip_text = true
		row.add_child(look.label("%d" % (i + 1), 13, look.FAINT))
		row.get_child(0).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(who)
		var up: Button = parts.button("", func() -> void:
			var now := held.duplicate()
			now.insert(i - 1, now.pop_at(i))
			mission.set_holders(_id, now), "up", say("menu.up"))
		up.disabled = i == 0
		row.add_child(up)
		row.add_child(parts.button("", func() -> void:
			var now := held.duplicate()
			now.remove_at(i)
			mission.set_holders(_id, now), "cross", say("menu.remove")))
		made.add_child(row)
	var more: Button = parts.button(say("post.add"), Callable(), "plus")
	var others: Array = mission.options("person").filter(func(o: Array) -> bool: return not o[0] in held and parts.same(mission.side_of("people." + str(o[0])), e.get("side")))
	# Whoever makes a post mostly has only squads so far. So one of their men can become somebody with a name here.
	var squads: Array = mission.ids("groups").filter(func(g: String) -> bool: return parts.same(mission.side_of(g), e.get("side"))).slice(0, 40)
	others.append_array(squads.map(func(g: String) -> Array: return [g, say("post.one_of", {"who": mission.title(g)}), "", say("post.new_one")]))
	more.disabled = others.is_empty() or held.size() >= int(mission.words.get("limits", {}).get("people_in_post", 6))
	more.tooltip_text = say("post.no_people") if others.is_empty() else ""
	more.pressed.connect(func() -> void: blank.choose_from(more.get_global_rect(), others, say("list.search"), func(now: String) -> void:
		if mission.part_of(now) != "groups":
			mission.set_holders(_id, held + [now])
			return
		window.ask_for_text(say("here.person_name"), "", say("ok"), func(called: String) -> void: _new_holder(post, now, called, held))))
	made.add_child(more)
	_tall(say("post.held_by"), made)
	_blank(say("post.takes"), "time", e.get("takes"), func(now: Variant) -> void: _change({"takes": now}), true, "0:20")
	_blank(say("post.leads"), "groups", e.get("leads"), func(now: Variant) -> void: _change({"leads": now if now is Array and not now.is_empty() else null}), true, say("post.no_groups"))
	_tall(say("post.vacant"), parts.choice([["go_on", say("post.go_on")], ["hold", say("post.hold")]], e.get("while_vacant", "go_on"), func(now: String) -> void: _change({"while_vacant": now if now != "go_on" else null})))
	_note_free_buttons()


func _new_holder(post: String, group: String, called: String, held: Array) -> void:
	if called.strip_edges() == "" or mission.entry(post) == null or mission.entry(group) == null:
		return
	mission._as_one(say("do.add", {"what": say("one.person")}), func() -> void:
		var person := _person_in(group, called.strip_edges().left(48), called)
		if person != "":
			mission.set_holders(post, held + [mission.name_of(person)]))


func _unit_type(e: Dictionary) -> void:
	_heading(say("one.unit_type"))
	_name(e)
	_choose(say("unit.from"), mission.unit_name(e.get("from")), false, mission.options("unit").filter(func(o: Array) -> bool: return o[0] != mission.name_of(_id)), func(now: String) -> void: _change({"from": now}))
	_tall(say("unit.about"), parts.area(mission.read(e.about) if e.get("about") is String else "", func(text: String) -> void: _change({"about": text if text != "" else null}), say("unit.about_hint"), 300, 3))
	_all.add_child(look.paragraph(say("unit.travels"), 5, 13, look.FAINT))
	_buttons()
