extends PanelContainer
## The right side of the window: what the chosen things are and what can be set on them. Which fields there are
## comes from the word list, so a new kind needs nothing here.

const MOST_WIDE := 286.0          # what one line may take here

var look: RefCounted
var parts: RefCounted
var desk: RefCounted
var window: CanvasLayer
var mission_details: RefCounted

var _all: VBoxContainer
var _x: LineEdit
var _z: LineEdit


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_all = look.column(9)
	add_child(parts.scroll(parts.padded(_all, 18, 16, 14, 16)))


func fill() -> void:
	# Whoever is writing goes on. News, such as the look of the map or what the check found, waits until they are done.
	var same: bool = _filled_for == [desk.chosen, desk.spots] and _filled_as == desk.work
	if desk.edits != null and same and _is_written_in():
		return
	_filled_for = [desk.chosen.duplicate(), desk.spots.duplicate()]
	_filled_as = desk.work
	# The panel is made anew a moment after every change, and must not take the cursor away from somebody who writes in it.
	if same:
		parts.fill_around(_all, _fill_now)
	else:
		_fill_now()

var _filled_for := []
var _filled_as := ""


# Whether something is written in a field here that hasn't been taken over yet.
func _is_written_in() -> bool:
	var field: Control = _all.get_viewport().gui_get_focus_owner() if _all.is_inside_tree() else null
	if not (field is LineEdit or field is TextEdit) or not _all.is_ancestor_of(field) or not field.has_meta("was") or field.text == str(field.get_meta("was")):
		return false
	if not field.focus_exited.is_connected(_written):
		field.focus_exited.connect(_written, CONNECT_ONE_SHOT)
	return true


func _written() -> void:
	fill.call_deferred()


func _fill_now() -> void:
	parts.clear(_all)
	_x = null
	_z = null
	if desk.edits == null:
		return
	if window.fill_helper_side(_all):
		return
	window.last_try.fill(_all)
	window.first_steps.fill(_all)
	if desk.work == "mission":
		mission_details.fill(_all)
	elif desk.chosen.is_empty():
		_map()
	elif desk.chosen.size() == 1:
		_one(desk.chosen[0])
	else:
		_many()
	_keep_width(_all)


# Words of other languages can be longer than the panel is wide, and it would push "Play it" out of a small window. So a button ends
# in "..." then, and a line goes on below.
func _keep_width(box: Control) -> void:
	for one in box.get_children():
		if one is Button and not one is OptionButton and one.text != "" and one.get_combined_minimum_size().x > MOST_WIDE:
			one.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			one.custom_minimum_size.x = MOST_WIDE
			if one.tooltip_text == "":
				one.tooltip_text = one.text
		elif one is Label and box is VBoxContainer and one.autowrap_mode == TextServer.AUTOWRAP_OFF and one.get_combined_minimum_size().x > MOST_WIDE:
			one.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elif one is Container:
			_keep_width(one)


## Back to the top, for what is new there.
func to_top() -> void:
	(get_child(0) as ScrollContainer).scroll_vertical = 0


## Puts the cursor into the name of what is chosen.
func focus_name() -> void:
	var field: LineEdit = mission_details.name_field if desk.work == "mission" else name_field
	if field != null and is_instance_valid(field) and field.is_inside_tree():
		field.grab_focus()
		field.select_all()


## While something is being moved, only the numbers of its place follow.
func follow() -> void:
	if _x == null or not is_instance_valid(_x) or desk.chosen.size() != 1:
		return
	var at: Vector2 = desk.map_data.middle_of(desk.layer_of(desk.chosen[0]), desk.entry(desk.chosen[0]))
	_x.text = parts.number_text(snappedf(at.x, 0.1))
	_z.text = parts.number_text(snappedf(at.y, 0.1))


# What the land offers, as in the picker. A press leads there.
func _good_for() -> void:
	var all: Array = desk.what_for()
	if all.is_empty():
		return
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	_all.add_child(look.label(desk.say("pick.good_for"), 13, look.FAINT))
	for one: Dictionary in all:
		var key := "pick.good.%s" % one.what
		var tip: String = desk.say(key + (".one" if one.get("count") == 1 else ".tip"), one)
		if one.has("at"):
			row.add_child(parts.button(desk.say(key), window.show_spot.bind(one.at, one.reach), "", tip))
		else:
			var plain: Label = look.label(desk.say(key), 13, look.SOFT)
			plain.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			plain.mouse_filter = Control.MOUSE_FILTER_STOP
			plain.tooltip_text = look.plain(tip)
			row.add_child(plain)
	_all.add_child(row)


# --- Nothing chosen: the map ---------------------------------------------------------------------

func _map() -> void:
	var map: Dictionary = desk.edits.scenario.get("map", {})
	_all.add_child(look.heading(desk.say("info.map")))
	var code := str(map.get("code", ""))
	_all.add_child(look.paragraph(code if code != "" else desk.say("info.no_map"), 2, 17, look.INK, 600))
	if window.view.half > 0.0:
		_all.add_child(look.label(desk.say("info.size", {"km": "%.2f" % (window.view.half * 0.002)}), 13, look.SOFT))
		_good_for()
	if desk.map_data.in_light(code, true) != "":
		var light: Control = parts.choice([[false, desk.say("light.day_short")], [true, desk.say("light.dusk_short")]], desk.map_data.is_dusk(code), window.set_dusk, true)
		light.tooltip_text = desk.say("light.tip")
		_all.add_child(parts.pair(desk.say("light.title"), light))
	var row: HFlowContainer = look.flow(6)          # longer words stand below one another
	row.add_child(parts.button(desk.say("info.other" if code != "" else "pick.title"), window.open_picker))
	if code != "":
		row.add_child(parts.button(desk.say("info.copy_code"), func() -> void:
			DisplayServer.clipboard_set(code)
			desk.tell(desk.say("info.code_copied"))))
	_all.add_child(row)
	if code == "":
		return
	var drawn := []
	for which in ["country.towns", "country.roads", "country.rivers", "country.lakes", "country.fords", "country.woods", "country.fields", "country.plateaus", "country.hills", "country.starts"]:
		if desk.is_drawn(which) and (desk.has_by_itself(which) or not desk.ids(which).is_empty()):
			drawn.append(desk.say("layer." + which))
	_all.add_child(look.gap(4))
	_all.add_child(look.paragraph(desk.say("info.land_made") if window.is_made_land() else desk.say("info.land_code") if drawn.is_empty() else desk.say("info.land_drawn", {"layers": ", ".join(drawn)}), 4, 13, look.FAINT))
	if window.mode == "map" and code != "" and not window.is_made_land() and (not drawn.is_empty() or ["buildings", "changes", "props", "craters"].any(func(which: String) -> bool: return not desk.ids(which).is_empty())):
		var before: Button = parts.button(desk.say("info.before"), Callable())
		before.tooltip_text = desk.say("info.before_tip")
		before.button_down.connect(window.show_before.bind(true))
		before.button_up.connect(window.show_before.bind(false))
		_all.add_child(before)
	_all.add_child(look.gap(6))
	_all.add_child(look.rule())
	_all.add_child(look.gap(2))
	_all.add_child(look.heading(desk.say("info.keys")))
	for i in range(1, 15):
		key_line(desk.say("info.key_%d" % i))


## "R|Turn": the key on the left, what it does on the right.
func key_line(line: String) -> void:
	var both: HBoxContainer = look.row(10)
	var key: Label = look.label(line.get_slice("|", 0), 13, look.SOFT, 560)
	key.custom_minimum_size.x = 104
	key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	both.add_child(key)
	both.add_child(look.paragraph(line.get_slice("|", 1), 2, 13, look.FAINT))
	_all.add_child(both)


# --- One thing -----------------------------------------------------------------------------------

func _one(id: String) -> void:
	var layer: String = desk.layer_of(id)
	var entry: Dictionary = desk.entry(id)
	var from_code: bool = desk.edits.entry(id) == null
	var free: bool = not desk.is_locked(id)
	var has_name: bool = desk.map_data.fields_of(layer, entry).has("name")
	name_field = null
	_all.add_child(look.heading(desk.kind_name(layer, str(entry.get("kind", "")))))
	if from_code and not has_name or not free or layer in ["places", "groups"]:
		_all.add_child(look.paragraph(desk.title_of(id), 2, 19, look.INK, 640))
	else:
		_name(id, has_name, entry)
	if from_code:
		_all.add_child(look.paragraph(desk.say(("one.map_yard" if entry.get("yard") == true else "one.map_house") if desk.houses.is_one(id) else "one.from_code"), 5, 13, look.FAINT))
	if layer == "country.roads" and _meets_town(entry):
		_all.add_child(look.paragraph(desk.say("one.road_in_town"), 4, 13, look.FAINT))
	if layer == "changes" and is_same(entry.get("gone"), true):
		_all.add_child(look.paragraph(desk.say("one.gone"), 4, 13, look.FAINT))
		if free:
			_all.add_child(parts.button(desk.say("one.put_back"), desk.remove))
	if not free:
		_all.add_child(look.paragraph(desk.say("one.locked"), 3, 13, look.WARN))
	elif layer != "places":
		_kinds([id])
		_all.add_child(look.gap(2))
		_fields([id])
		_place(id, layer, entry)
		if desk.can_round_off(id):
			_all.add_child(parts.button(desk.say("one.round_off"), desk.round_off.bind(id), "", desk.say("one.round_off_tip")))
		if layer == "country.roads" and not desk.loose_ends(id).is_empty():
			_all.add_child(parts.button(desk.say("one.join_road"), desk.join_road.bind(id), "", desk.say("one.join_road_tip")))
		if layer == "country.towns" and not desk.has_road(id):
			_all.add_child(look.gap(2))
			_all.add_child(look.paragraph(desk.say("one.no_road"), 3, 13, look.FAINT))
			_all.add_child(parts.button(desk.say("one.lead_road"), desk.lead_road_to.bind(id), "", desk.say("one.lead_road_tip")))
		if layer == "country.lakes" and not desk.roads_around(id).is_empty():
			_all.add_child(look.gap(2))
			_all.add_child(parts.button(desk.say("one.lead_around"), desk.lead_around.bind(id), "", desk.say("one.lead_around_tip")))
			if not desk.roads_over(id).is_empty():
				_all.add_child(parts.button(desk.say("one.bridge_over"), desk.bridge_over.bind(id), "", desk.say("one.bridge_over_tip")))
				_all.add_child(parts.button(desk.say("one.causeway_over"), desk.bridge_over.bind(id, "causeway"), "", desk.say("one.causeway_over_tip")))
		if desk.map_data.about(layer, entry).get("crosses", false) and desk.reach_over(id, true):
			_all.add_child(look.gap(2))
			_all.add_child(parts.button(desk.say("one.reach_over"), desk.reach_over.bind(id), "", desk.say("one.reach_over_tip")))
	elif desk.map_data.is_point(entry.get("at")):
		how_it_lies(_all, desk.map_data.point(entry.at))
	_all.add_child(look.gap(4))
	_buttons(free)
	if not from_code:
		_all.add_child(look.gap(4))
		if free:
			var note: TextEdit = parts.note(str(entry.get("note", "")), func(text: String) -> void: desk.set_fields({"note": text if text != "" else null}), desk.say("one.note"), 200)
			_all.add_child(note)
		var lock: Button = parts.check(desk.say("one.lock"), is_same(entry.get("locked"), true), func(on: bool) -> void: desk.lock_thing(id, on))
		_all.add_child(lock)


## Another kind of the same shape can take its place without being drawn again. For several only if they are of one layer.
func _kinds(ids: Array) -> void:
	var layer: String = desk.layer_of(ids[0])
	var entry: Dictionary = desk.entry(ids[0])
	var shape: String = desk.map_data.shape_of(layer, entry)
	if ids.any(func(id: String) -> bool: return desk.layer_of(id) != layer or desk.map_data.shape_of(layer, desk.entry(id)) != shape):
		return
	var same := []
	for kind in desk.kinds(layer):
		if kind != "" and desk.map_data.shape_of(layer, {"kind": kind}) == shape and desk.map_data.about(layer, {"kind": kind}).get("crosses") == desk.map_data.about(layer, entry).get("crosses"):
			same.append([kind, desk.kind_name(layer, kind)])
	if same.size() < 2:
		return
	var mixed: bool = ids.any(func(id: String) -> bool: return not parts.same(desk.entry(id).get("kind"), entry.get("kind")))
	if mixed:
		same.push_front(["", desk.say("one.mixed")])
	var pick: OptionButton = parts.chooser(same, "" if mixed else entry.get("kind"), func(kind: String) -> void:
		if kind != "":
			desk.change_kind(kind))
	pick.custom_minimum_size.x = 178
	_all.add_child(parts.pair(desk.say("one.kind"), pick))


## What people call it. A town has a name of its own that everybody reads. For all others it is the one in the file, written as people
## write it.
func _name(id: String, has_name: bool, entry: Dictionary) -> void:
	var title: String = desk.title_of(id)
	if has_name:
		var own: Variant = entry.get("name")
		var now: String = title if own is String and own != "" else ""
		name_field = parts.field(now, func(text: String) -> void:
			if text.strip_edges() != now:
				desk.set_fields({"name": text.strip_edges() if text.strip_edges() != "" else null}), desk.say("one.nameless"), 60)
	else:
		name_field = parts.field(title, func(text: String) -> void:
			if text.strip_edges() not in ["", title]:
				_rename(id, text), "", 48)
	name_field.add_theme_font_override("font", look.font(600))
	name_field.add_theme_font_size_override("font_size", 16)
	name_field.tooltip_text = desk.say("one.short_name", {"name": desk.name_of(id)})
	_all.add_child(name_field)

var name_field: LineEdit


func _rename(id: String, text: String) -> void:
	var now: String = desk.edits.rename(id, mission_details.short_name(text))
	if now == "":
		desk.tell(desk.edits.why)
		fill()
	else:
		desk.choose([now])


## Who can come near unseen, and from where not. L shows the same on the map.
func how_it_lies(into: Control, at: Vector2) -> void:
	var text: String = window.eyes.in_words(at) if window.eyes != null else ""
	if text != "":
		var said: Label = look.paragraph(text, 5, 13, look.SOFT)
		said.mouse_filter = Control.MOUSE_FILTER_STOP
		said.tooltip_text = desk.say("sight.words_tip")
		into.add_child(said)


func _place(id: String, layer: String, entry: Dictionary) -> void:
	if layer == "works" and str(entry.get("kind")) in desk.FIGHTS:
		how_it_lies(_all, desk.map_data.middle_of(layer, entry))
	var at: Vector2 = desk.map_data.middle_of(layer, entry)
	var most: float = maxf(window.view.half, 100.0) * 1.5
	var row: HBoxContainer = look.row(6)
	var go := func(value: float, east: bool) -> void:
		var now: Vector2 = desk.map_data.middle_of(layer, desk.entry(id))
		desk.nudge(Vector2(value - now.x, 0) if east else Vector2(0, value - now.y))
	_x = parts.number(snappedf(at.x, 0.1), -most, most, 0.1, go.bind(true))
	_z = parts.number(snappedf(at.y, 0.1), -most, most, 0.1, go.bind(false))
	for one in [_x, _z]:
		one.custom_minimum_size.x = 70
		row.add_child(one)
	_all.add_child(parts.pair(desk.say("one.place"), row, "m"))
	if desk.map_data.shape_of(layer, entry) == "line" and desk.points_of(id).size() > 1:        # a round lake or hill is one point
		var points: PackedVector2Array = desk.points_of(id)
		_all.add_child(parts.pair(desk.say("one.length"), look.label(desk.say("one.length_is", {"long": roundi(desk.map_data.length_of(points)), "count": points.size()}), 14, look.INK)))
		if layer == "country.roads":
			_all.add_child(parts.pair(desk.say("one.takes"), look.label(desk.time_for(desk.map_data.length_of(points), true), 14, look.INK)))


# --- What can be set -----------------------------------------------------------------------------

## Only fields that all of these have.
func _fields(ids: Array) -> void:
	var all := {}
	for i in ids.size():
		var one: Dictionary = desk.map_data.fields_of(desk.layer_of(ids[i]), desk.entry(ids[i]))
		if i == 0:
			all = one
			continue
		for f in all.keys():
			if not one.has(f) or one[f].get("type") != all[f].get("type") or one[f].get("least") != all[f].get("least") or one[f].get("most") != all[f].get("most"):
				all.erase(f)
	var gone: bool = ids.any(func(id: String) -> bool: return desk.layer_of(id) == "changes" and is_same(desk.entry(id).get("gone"), true))
	for f in all:
		# A house that is gone has no damage, and one that stands keeps its yard anyway.
		if f == "gone" or f == "name" and ids.size() == 1 or gone and f == "damage" or not gone and f == "keep_yard":
			continue
		_field(f, all[f], ids)


func _field(f: String, about: Dictionary, ids: Array) -> void:
	var entry: Dictionary = desk.entry(ids[0])
	if f == "mouth":
		about = about.merged({"usual": desk.map_data._number(entry.get("width"), about.least)})         # as wide as at its beginning
	var value: Variant = entry.get(f, about.get("usual"))
	if f == "facing":
		value = desk.map_data.facing_of(entry)
	var mixed: bool = ids.any(func(id: String) -> bool:
		return not parts.same(desk.map_data.facing_of(desk.entry(id)) if f == "facing" else desk.entry(id).get(f, about.get("usual")), value))
	if about.get("type") in ["number", "percent", "degrees"] and not (value is int or value is float):
		value = about.get("usual", about.get("least", 0))
	var give := func(now: Variant) -> void: desk.set_fields({f: now})
	var text: String = desk.called("what." + f, str(about.get("text", f)))
	for which in [desk.layer_of(ids[0]), str(entry.get("kind", ""))]:       # some call it something else, as a hollow its height
		text = desk.called("what.%s.%s" % [which, f], text)
	match about.get("type"):
		"yes_no":
			_all.add_child(parts.check(text, is_same(value, true), give))
		"side":
			_tall(text, parts.choice(window.side_choices(), null if mixed else value, give))
		"choice":
			var choices := []
			for one in about.get("choices", {}):
				choices.append([one, desk.called("what.%s.%s" % [f, one], str(about.choices[one]))])
			_tall(text, parts.choice(choices, null if mixed else value, give))
		"degrees":
			if int(about.get("step", 1)) == 90:
				_tall(text, parts.choice([[0, desk.say("way.north")], [90, desk.say("way.east")], [180, desk.say("way.south")], [270, desk.say("way.west")]], null if mixed else int(value), give))
			else:
				var row: HBoxContainer = look.row(6)
				row.add_child(parts.button(desk.say("one.swap"), desk.swap_facing, "", "X"))
				row.add_child(_number(value, 0, 359, 1, mixed, give))
				_all.add_child(parts.pair(text, row, "°"))
		"number", "percent":
			var least := float(about.get("least", 0))
			var most := float(about.get("most", 1000))
			var step := float(about.get("step", 1))
			var unit := "%" if about.type == "percent" else ("m" if f in ["radius", "width", "mouth", "height"] else "")
			if most <= least:
				return
			if (most - least) / step <= 1.0:
				# Only two values: a house stands or it is a ruin.
				_tall(text, parts.choice([[least, desk.say("one.whole") if f == "damage" else parts.number_text(least)], [most, desk.say("one.ruin") if f == "damage" else parts.number_text(most)]], null if mixed else float(value), give))
				return
			var both: HBoxContainer = look.row(8)
			both.add_child(_slider(float(value) if value != null else least, least, most, step, give))
			both.add_child(_number(value, least, most, step, mixed, give))
			_all.add_child(parts.pair(text, both, unit))
		"size":
			if mixed or not desk.map_data.is_point(value):
				return
			var row: HBoxContainer = look.row(6)
			for i in 2:
				var n: LineEdit = parts.number(value[i], about.least[i], about.most[i], float(about.get("step", 0.5)), func(now: float) -> void:
					var size: Array = desk.entry(ids[0]).get("size", value).duplicate()
					size[i] = now
					give.call(size))
				n.custom_minimum_size.x = 70
				row.add_child(n)
			row.add_child(look.label("m", 13, look.FAINT))
			row.get_child(-1).size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_tall(text, row)
		"dice":
			_all.add_child(parts.pair(text, parts.button(desk.say("one.dice"), desk.roll_look, "", desk.say("one.dice_tip"))))
		"text":
			if ids.size() == 1:
				var field: LineEdit = parts.field(desk.words_of.call(value) if value is String and desk.words_of.is_valid() else str(value if value != null else ""), func(now: String) -> void: give.call(now if now != "" else null), "", 60)
				field.custom_minimum_size.x = 178
				field.size_flags_horizontal = Control.SIZE_FILL
				_all.add_child(parts.pair(text, field))
		"ramps":
			if ids.size() == 1:
				_ramps(ids[0], text, about, entry.get("ramps", []) if entry.get("ramps") is Array else [])


func _tall(text: String, what: Control) -> void:
	var made: VBoxContainer = look.column(5)
	made.add_child(look.paragraph(text, 2, 14, look.SOFT))
	made.add_child(what)
	_all.add_child(made)


func _number(value: Variant, least: float, most: float, step: float, mixed: bool, give: Callable) -> LineEdit:
	var made: LineEdit = parts.number(float(value) if value != null else least, least, most, step, give)
	made.custom_minimum_size.x = 62
	if mixed:
		made.text = ""
		made.placeholder_text = desk.say("one.mixed")
		# Then every number counts as new, also the one that some of them have already.
		made.set_meta("was", INF)
	return made


func _slider(value: float, least: float, most: float, step: float, give: Callable) -> HSlider:
	var made := HSlider.new()
	made.focus_mode = Control.FOCUS_NONE
	made.min_value = least
	made.max_value = most
	made.step = step
	made.value = value
	made.custom_minimum_size = Vector2(104, 20)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.scrollable = false
	var line: StyleBoxFlat = look.box(Color(1, 1, 1, 0.16), 0, 1.5)
	var full: StyleBoxFlat = look.box(look.ACCENT, 0, 1.5)
	made.add_theme_stylebox_override("slider", line)
	made.add_theme_stylebox_override("grabber_area", full)
	made.add_theme_stylebox_override("grabber_area_highlight", full)
	# Only the end of a pull is a change, so one pull is one step for undo.
	made.drag_ended.connect(func(different: bool) -> void:
		if different:
			give.call(made.value))
	return made


func _ramps(id: String, text: String, about: Dictionary, ramps: Array) -> void:
	var made: VBoxContainer = look.column(5)
	made.add_child(look.label(text, 14, look.SOFT))
	for i in ramps.size():
		if not ramps[i] is Dictionary:
			continue
		var row: HBoxContainer = look.row(6)
		row.add_child(_number(desk.map_data._number(ramps[i].get("width"), about.usual), about.least, about.most, about.step, false, func(now: float) -> void:
			var all: Array = desk.entry(id).ramps.duplicate(true)
			all[i]["width"] = now
			desk.set_fields({"ramps": all})))
		row.add_child(look.label("m", 13, look.FAINT))
		row.add_child(parts.button("", desk.move_ramp.bind(id, i), "turn", desk.say("ramp.move")))
		row.add_child(parts.button("", func() -> void:
			var all: Array = desk.entry(id).ramps.duplicate(true)
			all.remove_at(i)
			desk.set_fields({"ramps": all}), "trash", desk.say("menu.remove")))
		made.add_child(row)
	made.add_child(parts.button(desk.say("ramp.add"), desk.add_ramp.bind(id, float(about.usual)), "plus"))
	_all.add_child(made)


# --- Several things ------------------------------------------------------------------------------

func _many() -> void:
	_all.add_child(look.heading(desk.say("many.chosen")))
	var part: String = desk.one_part()
	var number := part.get_slice("_", part.get_slice_count("_") - 1)
	var whole: String = desk.mission.readable(part.trim_suffix("_" + number) if number.is_valid_int() else part)
	_all.add_child(look.label(desk.say("many.count", {"count": desk.chosen.size()}) if part == "" or part.begins_with("group_") else whole, 19, look.INK, 640))
	var counts := {}
	for id in desk.chosen:
		var layer: String = desk.layer_of(id)
		var key := [layer, str(desk.entry(id).get("kind", ""))]
		counts[key] = counts.get(key, 0) + 1
	var words := PackedStringArray()
	for key in counts:
		words.append("%d × %s" % [counts[key], desk.kind_name(key[0], key[1])])
	_all.add_child(look.paragraph(", ".join(words), 5, 13, look.SOFT))
	if desk.front_of(desk.chosen.filter(func(id: String) -> bool: return desk.layer_of(id) == "works").map(desk.entry)) != Vector2.ZERO:
		how_it_lies(_all, desk.bounds_of_chosen().get_center())
	_all.add_child(look.gap(2))
	if part != "":
		_all.add_child(look.paragraph(desk.say("many.together"), 3, 13, look.FAINT))
	var free: bool = not desk.chosen_locked()
	if free:
		_kinds(desk.chosen)
		_fields(desk.chosen)
	_all.add_child(look.gap(4))
	_buttons(free)
	_all.add_child(parts.button(desk.say("pieces.save_these"), window.save_piece))
	if part != "" and free:
		_all.add_child(parts.button(desk.say("many.apart"), window.take_apart, "", desk.say("many.apart_tip")))


func _buttons(free: bool) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	row.add_child(parts.button(desk.say("menu.duplicate"), window.duplicate_chosen, "", "Ctrl+D"))
	if free:
		if desk.can_turn():
			row.add_child(parts.button(desk.say("menu.turn"), window.turn_by_key.bind(false), "", "R"))
		if desk.chosen.size() > 1 or desk.shape_of(desk.chosen[0]) in ["line", "area"]:
			row.add_child(parts.button(desk.say("menu.mirror"), desk.mirror, "", "M"))
		row.add_child(parts.button("", desk.remove, "trash", desk.say("menu.remove")))
	_all.add_child(row)


func _meets_town(road: Dictionary) -> bool:
	var line: PackedVector2Array = desk.map_data.points_of("country.roads", road)
	for id in desk.ids("country.towns"):
		var town = desk.entry(id)
		if town is Dictionary:
			var middle: Vector2 = desk.map_data.middle_of("country.towns", town)
			var reach: float = desk.map_data.width_of("country.towns", town) * 0.5
			for i in range(1, line.size()):
				if Geometry2D.get_closest_point_to_segment(middle, line[i - 1], line[i]).distance_to(middle) < reach:
					return true
	return false
