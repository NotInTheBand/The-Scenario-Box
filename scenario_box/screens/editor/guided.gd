extends RefCounted
## The guided first mission: a card that says what to do next, and a ring around the button for it. The maker does every step
## in the real window, with their own mission. What is done is worked out from the scenario each time, so somebody who
## goes back, undoes a step or does two at once is never stuck, and nothing about it is saved in the scenario.

const STEPS := ["map", "ours", "theirs", "goal", "trigger", "play"]
const WIDE := 330.0

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var desk: RefCounted:
	get: return window.desk
var mission: RefCounted:
	get: return window.mission

var on := false
var _box: PanelContainer
var _ring: Control
var _shown := []                 # what the card says now, so that it is only built anew when that changes
var _target: Control
var _spot := Rect2()             # or what to click on the map, on the screen


func say(key: String, values := {}) -> String:
	return look.say("map.guided." + key, values)


func start() -> void:
	stop()
	on = true
	window._problem_box.visible = false
	_box = parts.sheet("bottom")
	_box.name = "Guided"
	_ring = Ring.new()
	_ring.guide = self
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.z_index = 10
	window._root.add_child(_ring)
	_put_box()
	refresh()


func stop() -> void:
	if not on:
		return
	on = false
	_shown = []
	_target = null
	for one in [_box, _ring]:
		if is_instance_valid(one):
			one.queue_free()
	window._problem_box.visible = true
	window._details.fill.call_deferred()


# Above the details, or in the corner of the map picker while that covers the window.
func _put_box() -> void:
	var to: Control = window._picker if window._picker != null else window._details.get_parent()
	# The picker goes with everything in it.
	if not is_instance_valid(_box):
		_box = parts.sheet("bottom")
		_shown = []
	if _box.get_parent() == to:
		return
	if _box.get_parent() != null:
		_box.get_parent().remove_child(_box)
	to.add_child(_box)
	if to == window._picker:
		_box.custom_minimum_size.x = WIDE
		_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	else:
		to.move_child(_box, 0)


## Called in every frame while it is on.
func refresh() -> void:
	if not on:
		return
	if desk.edits == null:
		return stop()
	_put_box()
	_ring.get_parent().move_child(_ring, -1)
	var now := next()
	var part := _part(now)
	if now == "end" and not window.first_steps.is_done("tell"):
		part = "tell"            # the briefing isn't a step, because the mission can be played without it
	if _shown != [now, part]:
		_shown = [now, part]
		_fill(now, part)
	_target = target(now, part)
	_spot = _enemy_on_screen() if now == "trigger" and part == "choose" else Rect2()
	_ring.queue_redraw()


# --- What is done --------------------------------------------------------------------------------

func next() -> String:
	for step in STEPS:
		if not is_done(step):
			return step
	return "end"


func is_done(step: String) -> bool:
	match step:
		"map", "ours", "theirs":
			return window.first_steps.is_done(step)
		"goal":
			return not _finished_goals().is_empty()
		"trigger":
			return not _speaking().is_empty()
	return window.played


# Goals with everything filled in that their kind needs.
func _finished_goals() -> Array:
	return mission.ids("goals").filter(func(id: String) -> bool:
		var e: Dictionary = mission.entry(id)
		var about: Dictionary = mission.words.goals.get(str(e.get("do", "")), {})
		return str(e.get("do", "story")) != "story" and about.get("with", {}).keys().all(func(f: String) -> bool: return e.get(f) != null))


# Triggers that wait for something and then let somebody speak.
func _speaking() -> Array:
	return mission.ids("triggers").filter(func(id: String) -> bool:
		var e: Dictionary = mission.entry(id)
		return e.get("when") is Dictionary and not e.when.is_empty() and not e.when.values().has(null) and e.get("do") is Array \
			and e.do.any(func(s: Variant) -> bool: return s is Dictionary and s.get("talk") is String))


# --- What to press -------------------------------------------------------------------------------

# Some steps take several clicks. This says which one is next, for the text and for the ring.
func _part(step: String) -> String:
	match step:
		"map":
			if window._picker == null:
				return "open"
			return "roll" if window._picker.at < 0 else "use"
		"ours", "theirs":
			if desk.work != "mission":
				return "mission"
			if desk.layer != "groups":
				return "layer"
			if desk.tool.layer != "groups":
				return "tool"
			return "side" if desk.side != window.first_steps._side(step == "ours") else "click"
		"goal":
			if desk.work != "mission":
				return "mission"
			if desk.layer != "goals":
				return "layer"
			return "new" if mission.ids("goals").is_empty() else ("choose" if desk.chosen.is_empty() else "fill")
		"trigger":
			if desk.work != "mission":
				return "mission"
			if desk.layer == "triggers" and not mission.ids("triggers").is_empty():
				return "fill"
			if desk.layer != "groups":
				return "layer"
			if desk.chosen.size() == 1 and desk.chosen[0] in window.first_steps._enemies():
				return "press"
			return "drop" if desk.tool.layer != "" else "choose"
	return ""


## The control that the ring goes around, or null if it is the map or a field that anybody finds.
func target(step: String, part: String) -> Control:
	if window._sheet != null or window.blank.is_open() or window.handbook.is_open():
		return null
	match part:
		"use": return window._picker._use
		"mission": return window._works.mission
		"layer": return window._layer_rows.get({"ours": "groups", "theirs": "groups", "goal": "goals", "trigger": "groups"}[step])
		"tool": return _button(window._strip, mission.unit_name("rifles"))
		"side": return _button(window._side_box, _side_title(window.first_steps._side(step == "ours")))
		"new":
			# The large one in the middle, if nothing covers it.
			var large := _button(window._mission_sheet, look.say("map.new.goals"))
			return large if large != null and large.is_visible_in_tree() else _button(window._list, look.say("map.new.goals"))
	return window._play if step == "play" else null


# The enemy to click, unless it lies outside of what the map shows.
func _enemy_on_screen() -> Rect2:
	var there: Array = window.first_steps._enemies()
	if there.is_empty() or window._sheet != null or window.is_in_3d():
		return Rect2()
	var points: PackedVector2Array = desk.points_of(there[0])
	if points.is_empty():
		return Rect2()
	var at := points[0]
	var on_screen: Vector2 = window.view.get_global_transform() * window.view.to_screen(at)
	return Rect2(on_screen, Vector2.ZERO).grow(24.0) if window.view.get_global_rect().has_point(on_screen) else Rect2()


func _side_title(side: String) -> String:
	for one in window.side_choices():
		if one[0] == side:
			return one[1]
	return side


# The button with this text or tip.
func _button(inside: Node, text: String) -> Button:
	if not is_instance_valid(inside):
		return null
	for b in inside.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and (b.text == text or b.tooltip_text == text):
			return b
	return null


# --- The card ------------------------------------------------------------------------------------

func _fill(step: String, part: String) -> void:
	parts.clear(_box)
	var all: VBoxContainer = look.column(7)
	_box.add_child(parts.padded(all, 18, 14, 14, 14))
	var head: HBoxContainer = look.row(8)
	var count: Label = look.heading(say("count", {"at": STEPS.find(step) + 1, "of": STEPS.size()}) if step != "end" else say("title"), look.ACCENT)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(count)
	head.add_child(parts.button("", _ask_stop if step != "end" else stop, "cross", say("stop")))
	all.add_child(head)
	all.add_child(look.paragraph(say(step), 2, 17, look.INK, 640))
	if step == "end":
		all.add_child(look.paragraph(say("end_tell" if part == "tell" else "end_about"), 8, 14, look.SOFT))
		var told: bool = window.first_steps.is_done("tell")
		if not told:
			all.add_child(parts.main_button(look.say("map.next.do_tell"), window.first_steps.do_it.bind("tell")))
		all.add_child((parts.main_button if told else parts.button).call(say("read_on"), window.handbook.open.bind("next")))
		return
	all.add_child(look.paragraph(say("%s_about" % step), 5, 14, look.SOFT))
	var what := "do_%s_%s" % [step, part] if part != "" else "do_" + step
	if look.words.has("map.guided." + what):
		all.add_child(look.paragraph(say(what), 5, 14, look.INK, 560))
	elif look.words.has("map.guided.do_" + part):
		all.add_child(look.paragraph(say("do_" + part, {"what": _name_of_row(step)}), 4, 14, look.INK, 560))
	# The button for it isn't always in sight.
	if part == "open":
		all.add_child(parts.main_button(look.say("map.next.do_map"), window.open_picker))


func _name_of_row(step: String) -> String:
	return look.say("map.layer." + {"ours": "groups", "theirs": "groups", "goal": "goals", "trigger": "groups"}.get(step, "groups"))


func _ask_stop() -> void:
	window.ask_people(say("stop"), say("stop_text"), [[say("stop_no"), Callable()], [say("stop_yes"), stop]])


## A thin gold frame that breathes, around what comes next.
class Ring extends Control:
	var guide: RefCounted

	func _draw() -> void:
		var what: Control = guide._target
		var there: bool = what != null and is_instance_valid(what) and what.is_visible_in_tree()
		if not there and not guide._spot.has_area():
			return
		var box: Rect2 = get_global_transform().affine_inverse() * (what.get_global_rect() if there else guide._spot)
		var breath := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
		draw_rect(box.grow(3.0 + 2.0 * breath), Color(guide.look.INK, 0.55 + 0.45 * breath), false, 2.0)
