extends Control
## The sheet for the briefing: what is said before the battle, and what is drawn on the map meanwhile. The small map shows
## the drawings and the numbers of the places that the lines speak of.

const DRAWINGS := ["arrow", "circle", "cross"]
const INKS := {"blue": Color("2f5da8"), "red": Color("b03a2e"), "black": Color("2a2622")}
const MAP_HIGH := 240.0
const LEAST := 350.0                       # metres from top to bottom, about as much as players see at least

var sheet: Control
var mission: RefCounted:
	get: return sheet.mission
var parts: RefCounted:
	get: return sheet.parts
var look: RefCounted:
	get: return sheet.look

var _scroll: ScrollContainer
var _all: VBoxContainer
var _next := -1                    # the line to go on in after a new one
var _begun := ""                   # the mission in which the button made the first line
var _since := 0                    # the frame in which it came


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_all = look.column(6)
	_scroll = parts.scroll(parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	hidden.connect(left)               # also when the map comes back
	resized.connect(func() -> void:
		if visible:
			fill.call_deferred())


func tools() -> Array:
	var see: Button = parts.button(say("briefing.see"), Callable(), "eye", say("briefing.see_tip"))
	see.pressed.connect(func() -> void: sheet.window.seen_by_players.open(see.get_global_rect()))
	return [see]


# A first line that the button made and nobody wrote goes again, or the mission couldn't be played because of it.
func left() -> void:
	var begun := _begun
	_begun = ""
	if begun != "":
		(func() -> void:
			var all: Array = mission.briefing()
			if begun == str(sheet.desk.edits.scenario.get("id")) and all.size() == 1 and all[0] is Dictionary and all[0].get("say") is String and all[0].say == "" and not all[0].has("voice"):
				mission.set_briefing([])).call_deferred()


func hint() -> String:
	return say("hint.briefing")


func key(_event: InputEventKey) -> bool:
	return false


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func show_problems() -> void:
	if not is_instance_valid(_wrong):
		return
	parts.clear(_wrong)
	for f in sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("where", "")).begins_with("briefing")).slice(0, 6):
		_wrong.add_child(look.paragraph(f.text, 3, 13, look.THEIRS if f.level == "error" else look.WARN))

var _wrong: VBoxContainer


func fill() -> void:
	var before := _scroll.scroll_vertical
	parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_all.add_child(look.paragraph(say("briefing.about"), 6, 14, look.SOFT))
	_wrong = look.column(3)
	_all.add_child(_wrong)
	show_problems()
	var all: Array = mission.briefing()
	_plan(all)
	_all.add_child(look.gap(6))
	_all.add_child(look.heading(say("briefing.said")))
	var number := 0
	for i in mini(all.size(), 60):
		if not is_drawing(all[i]):
			var here: Dictionary = all[i] if all[i] is Dictionary else {}
			if here.get("look") is String:
				number += 1
			_line(all, i, here, number if here.get("look") is String else 0)
	_add([["briefing.add_line", func() -> void: _new_line(mission.briefing().size())]])
	_all.add_child(look.gap(6))
	_all.add_child(look.heading(say("briefing.drawn")))
	for i in mini(all.size(), 60):
		if is_drawing(all[i]):
			_drawing(i, all[i])
	_add(DRAWINGS.map(func(what: String) -> Array: return ["briefing.add_" + what, _new_drawing.bind(what)]))
	_scroll.set_deferred("scroll_vertical", before)


static func is_drawing(one: Variant) -> bool:
	return one is Dictionary and one.has("draw")


func _add(some: Array) -> void:
	var row: HFlowContainer = look.flow(6)
	for one in some:
		row.add_child(parts.button(say(one[0]), one[1], "plus"))
	_all.add_child(row)


# --- Lines ---------------------------------------------------------------------------------------

func _line(all: Array, i: int, e: Dictionary, number: int) -> void:
	var row: HBoxContainer = look.row(6)
	var mark: Label = look.label(str(number) if number > 0 else "", 14, look.ACCENT, 640)
	mark.custom_minimum_size.x = 16
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	var who: OptionButton = parts.chooser(mission.options("person").map(func(o: Array) -> Array: return [o[0], o[1]]), e.get("who"), func(now: String) -> void: _change(i, "who", now))
	who.custom_minimum_size.x = 150 if _all.custom_minimum_size.x > 420.0 else 110
	who.fit_to_longest_item = false        # the room belongs to what they say
	row.add_child(who)
	var text: TextEdit = parts.speech(mission.read(e.get("say", "")), func(now: String) -> void: _change(i, "say", now), _new_line.bind(i + 1), say("briefing.ask_%d" % (i + 1) if i < 3 else "talk.says"), 600, func() -> void:
		if not e.has("voice"):
			_put_at(i, null))
	_keep_no_empty(text, i)
	row.add_child(text)
	row.add_child(place_chip(sheet, e.get("look"), say("briefing.look"), func(now: Variant) -> void: _change(i, "look", now)))
	row.add_child(sheet.talking.line_button(e, func(fields: Dictionary) -> void: _put(i, sheet.talking.changed(e, fields))))
	var before := _said_before(all, i)
	var up: Button = parts.button("", func() -> void: _swap(before, i), "up", say("menu.up"))
	up.disabled = before < 0
	row.add_child(up)
	row.add_child(parts.button("", _put_at.bind(i, null), "cross", say("menu.remove")))
	_all.add_child(parts.beside_speech(row, _all.custom_minimum_size.x, 22.0))
	# The sheet may be filled more than once then: a new person, and what the check found.
	if _next == i and Engine.get_process_frames() - _since < 10:
		text.grab_focus.call_deferred()


static func _said_before(all: Array, i: int) -> int:
	for k in range(i - 1, -1, -1):
		if not is_drawing(all[k]):
			return k
	return -1


# As in a talk: Enter begins another line, and whoever is done just goes elsewhere. The empty one that stays behind would be a
# mistake, so it goes. Backspace in it does the same at once.
func _keep_no_empty(text: TextEdit, i: int) -> void:
	text.focus_entered.connect(func() -> void: _writes_in = i)
	if i == 0:
		return
	text.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_BACKSPACE and text.text == "":
			text.accept_event()
			_next = _said_before(mission.briefing(), i)
			_put_at(i, null))
	if text.text == "":
		text.focus_exited.connect(func() -> void:
			if text.text != "" or not get_window().has_focus():
				return
			await get_tree().process_frame
			await get_tree().process_frame
			var all: Array = mission.briefing()
			var goes_on: bool = _writes_in == i and get_viewport().gui_get_focus_owner() is TextEdit
			if i < all.size() and all[i] is Dictionary and str(all[i].get("say", "")) == "" and not all[i].has("voice") and not is_drawing(all[i]) and not goes_on:
				_put_at(i, null))

var _writes_in := -1


static func _said_after(all: Array, i: int) -> int:
	for k in range(i + 1, all.size()):
		if not is_drawing(all[k]):
			return k
	return -1


## A place that may stay empty, small enough for the end of a line.
static func place_chip(of: Control, value: Variant, tip: String, done: Callable) -> Button:
	# Most lines point nowhere, so that takes no more room than a sign to press.
	if value == null:
		var none: Button = of.parts.button("", Callable(), "eye", tip)
		none.pressed.connect(func() -> void: of.window.blank.ask(none.get_global_rect(), "place", null, done))
		none.modulate.a = 0.55
		return none
	var made: Button = of.window.blank.chip({"spot": "", "field": "look", "kind": "place", "value": value}, func(chip: Button) -> void:
		of.window.blank.ask(chip.get_global_rect(), "place", value, done, true), 13)
	made.tooltip_text = tip
	made.clip_text = true
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	made.custom_minimum_size = Vector2(118, 30)
	return made


## Ready to write, for whoever came by the button: with nothing said yet the first line is there already.
func begin() -> void:
	if mission.briefing().is_empty():
		_begun = str(sheet.desk.edits.scenario.get("id"))
	if mission.briefing().all(is_drawing):
		_new_line(mission.briefing().size())


# Whoever spoke the line before goes on, because that is so most of the time.
func _new_line(at: int) -> void:
	var all: Array = mission.briefing()
	var from := _said_before(all, at)
	var others: Array = mission.options("person")
	var who: Variant = all[from].get("who") if from >= 0 and all[from] is Dictionary else (others[0][0] if not others.is_empty() else null)
	if who == null:
		mission._as_one(say("do.add", {"what": say("one.person")}), func() -> void:
			if mission.far_away(sheet.desk.side) != null:
				_new_line(at))
		sheet.window.toast(say("talk.far_away_speaks"))
		return
	_next = at
	_since = Engine.get_process_frames()
	# One empty line is enough to go on in.
	if from == at - 1 and from >= 0 and _said_after(all, from) < 0 and str(all[from].get("say", "")) == "":
		_next = from
		return fill()
	all.insert(at, {"who": who, "say": ""})
	mission.set_briefing(all)


# --- Drawings ------------------------------------------------------------------------------------

# It leads from where the players start to their first goal, or marks that goal, if both are at places that stay.
func _new_drawing(what: String) -> void:
	var made := {"draw": what, "ink": "blue" if what == "arrow" else "red"}
	var goals: Array = mission.ids("goals").map(_where_the_goal_is)
	goals = goals.filter(func(place: Variant) -> bool: return _middle(place) != null)
	mission._as_one(say("do.add", {"what": say("briefing." + what)}), func() -> void:
		if not goals.is_empty():
			made["to" if what == "arrow" else "at"] = goals[0]
		if what == "arrow":
			var from: Variant = _where_they_start()
			if from != null and from != made.get("to"):
				made["from"] = from
		_put_at(mission.briefing().size(), made))


# The place of a goal that is open from the start. Whoever has to be stopped on a way is met where that way leads first.
func _where_the_goal_is(id: String) -> Variant:
	var goal: Variant = mission.entry(id)
	if not goal is Dictionary or mission._yes(goal.get("waits")):
		return null
	if goal.has("place") or not goal.get("group") is String:
		return goal.get("place")
	for order in sheet.window.quick.way_of("groups." + goal.group):
		if order is Dictionary and _middle(order.get("place")) != null:
			return order.place
	return null


# The area in which the first group of a player stands, a new one if there is none, and null without such a group.
func _where_they_start() -> Variant:
	for id in mission.ids("groups"):
		var at: Variant = mission.stands(id)
		if mission.leader(mission.entry(id)) != "player" or mission._yes(mission.entry(id).get("waits")) or not at is Vector2:
			continue
		for area in mission.ids("areas"):
			var middle: Variant = _middle(mission.name_of(area))
			if middle != null and middle.distance_to(at) < sheet.desk.map_data.width_of("places", mission.entry(area)) * 0.5:
				return mission.name_of(area)
		var text: String = say("briefing.start_of", {"who": mission.title(id)})
		var made: String = mission.add("places", {"name": text, "at": [roundf(at.x), roundf(at.y)], "radius": 30}, text)
		return mission.name_of(made) if made != "" else null
	return null


func _drawing(i: int, e: Dictionary) -> void:
	var row: HFlowContainer = look.flow(6)
	var kind: OptionButton = parts.chooser(DRAWINGS.map(func(what: String) -> Array: return [what, say("briefing." + what)]), e.draw, func(now: String) -> void:
		var made := e.duplicate(true)
		made["draw"] = now
		# The end of an arrow is what a circle or a cross goes around.
		if now == "arrow" and made.has("at"):
			made["to"] = made.at
		elif now != "arrow" and made.has("to"):
			made["at"] = made.to
		for key in ["at"] if now == "arrow" else ["from", "to"]:
			made.erase(key)
		_put(i, made))
	kind.custom_minimum_size.x = 96
	row.add_child(kind)
	for key in ["from", "to"] if e.draw is String and e.draw == "arrow" else ["at"]:
		var word: Label = look.label(say("briefing." + key), 13, look.SOFT)
		word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(word)
		var chip: Button = sheet.window.blank.chip({"spot": "", "field": key, "kind": "place", "value": e.get(key)}, func(c: Button) -> void:
			sheet.window.blank.ask(c.get_global_rect(), "place", e.get(key), func(now: Variant) -> void: _change(i, key, now)), 14)
		row.add_child(chip)
	var ink: OptionButton = parts.chooser(INKS.keys().map(func(n: String) -> Array: return [n, mission.shown("ink", n)]), e.get("ink", "black"), func(now: String) -> void: _change(i, "ink", now))
	row.add_child(ink)
	row.add_child(parts.field(mission.read(e.text) if e.get("text") is String else "", func(now: String) -> void: _change(i, "text", now if now.strip_edges() != "" else null), say("briefing.words"), 60))
	row.add_child(parts.button("", _put_at.bind(i, null), "cross", say("menu.remove")))
	_all.add_child(row)


# --- The small map -------------------------------------------------------------------------------

func _plan(all: Array) -> void:
	var area := Rect2()
	for one in all:
		for key in ["look", "from", "to", "at"] if one is Dictionary else []:
			var at: Variant = _middle(one.get(key))
			if at != null:
				area = Rect2(at, Vector2.ZERO).grow(60.0) if not area.has_area() else area.merge(Rect2(at, Vector2.ZERO).grow(60.0))
	if not area.has_area():
		return
	var plan: Control = sheet.window.copy_of_view()
	plan.work = "map"
	plan.draw_arrows = Callable()
	plan.things = func() -> Array: return sheet.desk.things().filter(func(thing: Array) -> bool: return not thing[1] in ["groups", "places"])
	plan.draw_over = func(on: Control) -> void: _draw_plan(on, plan)
	plan.custom_minimum_size = Vector2(0, MAP_HIGH)
	plan.size = Vector2(_all.custom_minimum_size.x, MAP_HIGH)
	plan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_all.add_child(plan)
	# Closer, there would be two houses and no road to know the place by.
	plan.fit(area.grow(maxf(0.0, (LEAST - area.size.y) * 0.5)), 24.0)
	# At the edge of the map it moves over, so that no empty strip stays beside the land.
	var seen: Rect2 = plan.seen()
	var land: Rect2 = plan.whole()
	var to := seen.get_center()
	for i in 2:
		if seen.size[i] < land.size[i]:
			to[i] = clampf(to[i], land.position[i] + seen.size[i] * 0.5, land.end[i] - seen.size[i] * 0.5)
	plan.go_to(to)


func _middle(place: Variant) -> Variant:
	var e: Variant = mission.entry("places." + place) if place is String else null
	return sheet.desk.map_data.point(e.at) if e != null and sheet.desk.map_data.is_point(e.get("at")) else null


func _draw_plan(on: Control, plan: Control) -> void:
	var put: Transform2D = plan.put()
	var number := 0
	for one in mission.briefing().slice(0, 60):
		if not one is Dictionary:
			continue
		var ink: Color = INKS.get(one.get("ink"), INKS.black)
		if is_drawing(one):
			var to: Variant = _middle(one.get("to" if parts.same(one.draw, "arrow") else "at"))
			if to == null:
				continue
			var at: Vector2 = put * to
			if parts.same(one.draw, "arrow"):
				var from: Variant = _middle(one.get("from"))
				if from == null or from == to:
					continue
				var way: Vector2 = (at - put * from).normalized()
				on.draw_line(put * from, at - way * 10.0, ink, 4.0, true)
				on.draw_colored_polygon(PackedVector2Array([at, at - way.rotated(0.45) * 20.0, at - way.rotated(-0.45) * 20.0]), ink)
			elif parts.same(one.draw, "circle"):
				var e: Dictionary = mission.entry("places." + one.at)
				on.draw_arc(at, maxf(sheet.desk.map_data.width_of("places", e) * 0.5 * plan.zoom, 12.0), 0, TAU, 48, ink, 3.0, true)
			else:
				on.draw_line(at - Vector2(10, 10), at + Vector2(10, 10), ink, 4.0, true)
				on.draw_line(at - Vector2(10, -10), at + Vector2(10, -10), ink, 4.0, true)
			if one.get("text") is String:
				plan.write(on, at + Vector2(0, 22), look.plain(mission.read(one.text), 60), 14, ink, 600)
		elif one.get("look") is String:
			number += 1
			var spot: Variant = _middle(one.look)
			if spot != null:
				var at: Vector2 = put * spot
				on.draw_circle(at, 11.0, INKS.black, true, -1, true)
				var wide: float = look.font(700).get_string_size(str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				on.draw_string(look.font(700), at + Vector2(-wide * 0.5, 5), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)


# --- Changing ------------------------------------------------------------------------------------

func _change(i: int, key: String, value: Variant) -> void:
	var all: Array = mission.briefing()
	var e: Dictionary = all[i].duplicate(true) if i < all.size() and all[i] is Dictionary else {}
	if value == null:
		e.erase(key)
	else:
		e[key] = value
	_put(i, e)


func _put(i: int, e: Dictionary) -> void:
	var all: Array = mission.briefing()
	if i < all.size():
		all[i] = e
		mission.set_briefing(all)


## A new one at the end, or null to take this one out.
func _put_at(i: int, e: Variant) -> void:
	var all: Array = mission.briefing()
	if e == null:
		all.remove_at(i)
	else:
		all.insert(i, e)
	mission.set_briefing(all)


func _swap(a: int, b: int) -> void:
	var all: Array = mission.briefing()
	var one: Variant = all[a]
	all[a] = all[b]
	all[b] = one
	mission.set_briefing(all)
