extends Control
## The plain sheets of the mission: talks line by line, goals in the order the players see them, and switches and counters.

const HOW := ["radio", "near", "shout", "thought"]

var sheet: Control
var _scroll: ScrollContainer
var _all: VBoxContainer
var _shown := ""
var _after := []                   # the field to go on in after a new line: [talk, line]


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_all = sheet.look.column(6)
	_scroll = sheet.parts.scroll(sheet.parts.padded(_all, 26, 20, 26, 60))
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
	return say("hint." + sheet.desk.layer)


func key(_event: InputEventKey) -> bool:
	return false


func show_problems() -> void:
	pass


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func fill() -> void:
	var row: String = sheet.desk.layer
	var before := _scroll.scroll_vertical if _shown == row else 0
	_shown = row
	sheet.parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var some: Array = sheet.mission.ids(row)
	if some.is_empty():
		_all.add_child(sheet.look.paragraph(say(row + ".none"), 5, 16, sheet.look.SOFT))
	for id in some.slice(0, 100):
		match row:
			"talks": _talk(id)
			"goals": _simple(id, sheet.tell.plain(sheet.tell.goal(sheet.mission.entry(id))) if str(sheet.mission.entry(id).get("do")) != "story" else say("goal.story_decides"), _goal_words(id))
			"posts": _simple(id, _holder_words(id), _post_words(id))
			"values": _simple(id, _value_words(id), _used_words(id))
	if some.size() > 100:
		_all.add_child(sheet.look.label(say("list.more", {"count": some.size() - 100}), 14, sheet.look.FAINT))
	_scroll.set_deferred("scroll_vertical", before)


func _goal_words(id: String) -> String:
	var e: Dictionary = sheet.mission.entry(id)
	var out := []
	if e.get("side") is String:
		out.append(sheet.mission.title("sides." + e.side))
	if sheet.mission._yes(e.get("optional")):
		out.append(say("goal.optional"))
	if sheet.mission._yes(e.get("waits")):
		out.append(say("goal.by_trigger"))
	return ", ".join(out)


func _holder_words(id: String) -> String:
	var held: Variant = sheet.mission.entry(id).get("held_by")
	var names: Array = held.slice(0, 6).map(func(p: Variant) -> String: return sheet.mission.shown("person", p)) if held is Array else []
	return say("post.nobody") if names.is_empty() else (say("post.only", {"who": names[0]}) if names.size() == 1 else say("post.first", {"who": names[0], "then": ", ".join(names.slice(1))}))


func _post_words(id: String) -> String:
	var e: Dictionary = sheet.mission.entry(id)
	var out := []
	if e.get("side") is String:
		out.append(sheet.mission.title("sides." + e.side))
	if e.get("leads") is Array and not e.leads.is_empty():
		out.append(say("post.leads_words", {"what": sheet.tell.value_text("groups", e.leads)}))
	return ", ".join(out)


func _value_words(id: String) -> String:
	var e: Dictionary = sheet.mission.entry(id)
	return say("value.%s" % e.type) + ", " + say("value.starts", {"what": sheet.tell.value_text("anything", e.get("start"))}) if e.get("type") in ["switch", "number", "word"] else ""


func _used_words(id: String) -> String:
	var users := {}
	for one in sheet.mission.used_by(id):
		users[sheet.mission.title(one.id)] = true
	return say("value.used", {"by": ", ".join(users.keys().slice(0, 4)) + (" …" if users.size() > 4 else "")}) if not users.is_empty() else say("value.unused")


func _panel(id: String) -> VBoxContainer:
	var on: bool = id in sheet.desk.chosen
	var box := PanelContainer.new()
	var style: StyleBoxFlat = sheet.look.box(Color(1, 1, 1, 0.035 if not on else 0.06), 14, 10)
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.border_color = Color(1.0, 0.5, 0.15) if on else Color(1, 1, 1, 0.1)
	box.add_theme_stylebox_override("panel", style)
	box.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			sheet.window._let_go()
			sheet.desk.choose.call_deferred([id])
			if event.button_index == MOUSE_BUTTON_RIGHT:
				sheet.window.open_entry_menu.call_deferred(box.get_global_transform() * event.position))
	_all.add_child(box)
	var all: VBoxContainer = sheet.look.column(5)
	box.add_child(all)
	return all


func _problems(id: String, into: VBoxContainer) -> void:
	for f in sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id).slice(0, 3):
		into.add_child(sheet.look.paragraph(f.text, 2, 13, sheet.look.THEIRS if f.level == "error" else sheet.look.WARN))


func _simple(id: String, text: String, small: String) -> void:
	var all := _panel(id)
	all.add_child(sheet.look.paragraph(sheet.mission.title(id), 1, 16, sheet.look.INK, 600))
	if text != "":
		all.add_child(sheet.look.paragraph(text.left(1).to_upper() + text.substr(1), 2, 14, sheet.look.SOFT))
	if small != "":
		all.add_child(sheet.look.paragraph(small, 2, 13, sheet.look.FAINT))
	_problems(id, all)


# --- Talks ---------------------------------------------------------------------------------------

func _talk(id: String) -> void:
	var mission: RefCounted = sheet.mission
	var e: Dictionary = mission.entry(id)
	var all := _panel(id)
	var head: HBoxContainer = sheet.look.row(8)
	var name: Label = sheet.look.paragraph(mission.title(id), 1, 16, sheet.look.INK, 600)
	head.add_child(name)
	head.add_child(sheet.look.label(_used_words(id), 13, sheet.look.FAINT))
	all.add_child(head)
	var lines: Array = e.lines if e.get("lines") is Array else []
	var people: Array = mission.options("person").map(func(o: Array) -> Array: return [o[0], o[1]])
	for i in mini(lines.size(), 60):
		var line: Dictionary = lines[i] if lines[i] is Dictionary else {}
		var row: HBoxContainer = sheet.look.row(6)
		var who: OptionButton = sheet.parts.chooser(people, line.get("who"), func(now: String) -> void: mission.put_in(id, "lines.%d.who" % i, now))
		who.custom_minimum_size.x = 170
		row.add_child(who)
		var how: OptionButton = sheet.parts.chooser(HOW.map(func(h: String) -> Array: return [h, say("talk." + h)]), line.get("by", "radio"), func(now: String) -> void: mission.put_in(id, "lines.%d.by" % i, now if now != "radio" else null))
		how.custom_minimum_size.x = 104
		row.add_child(how)
		var raw: String = str(line.get("say", ""))
		var text: LineEdit = sheet.parts.field(mission.read(raw), func(now: String) -> void: mission.put_in(id, "lines.%d.say" % i, now), say("talk.says"), 400)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.text_submitted.connect(func(_t: String) -> void: _next_line(id, i))
		row.add_child(text)
		row.add_child(sheet.parts.button("", func() -> void: mission.take_out(id, ["lines.%d" % i]), "cross", say("menu.remove")))
		all.add_child(row)
		if _after == [id, i]:
			_after = []
			text.grab_focus.call_deferred()
	var add: Button = sheet.parts.button(say("talk.add_line"), func() -> void: _next_line(id, lines.size() - 1), "plus")
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	all.add_child(add)
	if people.is_empty():
		all.add_child(sheet.look.paragraph(say("talk.no_people"), 2, 13, sheet.look.WARN))
		var first: Button = sheet.parts.button(say("new.people"), _first_speaker.bind(id), "plus")
		first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		all.add_child(first)
	if e.has("then_ask"):
		all.add_child(sheet.look.paragraph(say("talk.asks", {"what": mission.read(e.then_ask.get("text", "")) if e.then_ask is Dictionary else ""}), 2, 13, sheet.look.SOFT))
	_problems(id, all)


## Somebody who speaks, without leaving the talk: it goes on with their first line.
func _first_speaker(id: String) -> void:
	sheet.window.ask_for_text(say("talk.who_speaks"), "", say("ok"), func(text: String) -> void:
		var mission: RefCounted = sheet.mission
		mission._as_one(say("do.add", {"what": say("one.person")}), func() -> void:
			if mission.add("people", {"name": text, "side": sheet.desk.side}, text) == "":
				sheet.desk.tell(sheet.desk.edits.why)
			elif mission.entry(id) != null and not mission.entry(id).get("lines"):
				_next_line(id, -1)))


## A new line after this one. The last two speakers take turns.
func _next_line(id: String, i: int) -> void:
	var mission: RefCounted = sheet.mission
	var e: Variant = mission.entry(id)
	if e == null:
		return
	var lines: Array = e.lines if e.get("lines") is Array else []
	var who: Variant = null
	var others: Array = mission.options("person")
	if i >= 1 and lines[i - 1] is Dictionary:
		who = lines[i - 1].get("who")
	elif i == 0 and lines[0] is Dictionary:
		who = lines[0].get("who")
	elif not others.is_empty():
		who = others[0][0]
	_after = [id, i + 1]
	mission.insert(id, "lines", i + 1, [{"who": who, "say": ""}])
