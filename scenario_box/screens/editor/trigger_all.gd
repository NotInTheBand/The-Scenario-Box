extends RefCounted
## All triggers of the mission as sentences, folder by folder: to look through, to choose several of them, and to put in order by
## dragging. It is what the sheet of sentences shows while no single trigger is open. It keeps nothing but what is folded and
## searched for.

const MOST := 200
const AT_ONCE := 40                 # ms for the first rows when the list is opened, and then in each picture
const THEN := 12
const SEARCH_FROM := 8              # fewer triggers need no search

var lines: Control                  # trigger_lines.gd, on which it stands
var sheet: Control:
	get: return lines.sheet
var window: CanvasLayer:
	get: return lines.sheet.window
var mission: RefCounted:
	get: return lines.sheet.mission
var desk: RefCounted:
	get: return lines.sheet.desk
var look: RefCounted:
	get: return lines.sheet.look
var parts: RefCounted:
	get: return lines.sheet.parts

var _wanted := ""
var _into: VBoxContainer
var _rest := []                     # triggers whose rows are still to be made: {"id", "folder"}, or with "id" "" a heading and its "count"
var _left_out := 0                  # more than the list shows
var _rows := []                     # {"id", "folder", "row"}; with "id" "" the heading of a folder
var _from := ""                     # the trigger under the pressed button
var _from_at := Vector2.ZERO
var _drop := {}                     # {"folder", "before", "y"}


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


## Only just `opened`: the first rows are there at once, and the others follow with `go_on`.
func fill(into: VBoxContainer, opened := false) -> void:
	_from = ""
	forget()
	_drop = {}
	if mission.ids("triggers").is_empty():
		into.add_child(parts.nothing_yet(say("triggers.none"), [[say("new.triggers"), window.new_entry.bind("triggers")], [say("ready.open"), window.ready_made.open]]))
		return
	if mission.ids("triggers").size() >= SEARCH_FROM:
		var find: LineEdit = parts.field(_wanted, Callable(), say("triggers.find"), 60)
		find.text_changed.connect(func(text: String) -> void:
			_wanted = text
			_fill_rows())
		into.add_child(find)
		into.add_child(look.gap(6))
	else:
		_wanted = ""
	_into = look.column(2)
	into.add_child(_into)
	_fill_rows(opened)


func is_filling() -> bool:
	return not _rest.is_empty()


func forget() -> void:
	_rest = []


func go_on() -> void:
	_go_on(Time.get_ticks_msec() + THEN)


func _fill_rows(opened := false) -> void:
	parts.clear(_into)
	_rows = []
	_rest = []
	var all: Array = window.in_order(mission.ids("triggers"))
	if _wanted.strip_edges() != "":
		var words: PackedStringArray = _wanted.to_lower().split(" ", false)
		all = all.filter(func(id: String) -> bool:
			var text: String = (mission.title(id) + " " + mission.folder(id) + " " + _sentence(id)).to_lower()
			return Array(words).all(func(word: String) -> bool: return text.contains(word)))
		if all.is_empty():
			_into.add_child(look.paragraph(say("list.nothing"), 3, 14, look.FAINT))
	var count := {}
	for id in all:
		count[mission.folder(id)] = count.get(mission.folder(id), 0) + 1
	var last: Variant = null
	for id in all.slice(0, MOST):
		var folder: String = mission.folder(id)
		if folder != last and (count.size() > 1 or folder != ""):
			_rest.append({"id": "", "folder": folder, "count": count[folder]})
		last = folder
		if not window._folded.has(folder) or _wanted != "":
			_rest.append({"id": id, "folder": folder})
	_left_out = maxi(0, all.size() - MOST)
	_go_on(Time.get_ticks_msec() + AT_ONCE if opened else 0)


# Until that time, or with 0 to the end.
func _go_on(until: int) -> void:
	while not _rest.is_empty():
		var one: Dictionary = _rest.pop_front()
		if one.id == "":
			_into.add_child(_heading(one.folder, one.count))
		elif mission.entry(one.id) != null:
			var row := _row(one.id)
			_into.add_child(row)
			_rows.append({"id": one.id, "folder": one.folder, "row": row})
		if until > 0 and Time.get_ticks_msec() >= until:
			break
	if _rest.is_empty() and _left_out > 0:
		_into.add_child(look.label(say("list.more", {"count": _left_out}), 14, look.FAINT))
		_left_out = 0


func _sentence(id: String) -> String:
	var told: Dictionary = sheet.in_short(id)
	return say("group.when_then", told) if mission.part_of(id) == "events" else str(told.then)


# A click folds it here and in the list on the left. A double click would be one more thing to know: its name is a field on the right.
func _heading(folder: String, count: int) -> Control:
	var closed: bool = window._folded.has(folder) and _wanted == ""
	var made: Button = parts.button("%s  %d" % [folder if folder != "" else say("list.no_folder"), count], func() -> void:
		if closed:
			window._folded.erase(folder)
		else:
			window._folded[folder] = true
		window._fill_list.call_deferred()
		_fill_rows.call_deferred(), "right" if closed else "down")
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	made.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 30, 4))
	made.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and folder != "":
			window.open_list_menu.call_deferred(made.get_global_rect().position + event.position, [["triggers.choose_folder", desk.choose.bind(_in_folder(folder))], ["triggers.rename_folder", _ask_name.bind(folder)]]))
	_rows.append({"id": "", "folder": folder, "row": made})
	return made


func _in_folder(folder: String) -> Array:
	return mission.ids("triggers").filter(func(id: String) -> bool: return mission.folder(id) == folder)


func _ask_name(folder: String) -> void:
	window.ask_for_text(say("triggers.rename_folder"), folder, say("ok"), func(text: String) -> void: mission.put_in_folder(_in_folder(folder), text))


func _row(id: String) -> Control:
	var row := PanelContainer.new()
	var is_chosen: bool = id in desk.chosen
	var plain: StyleBoxFlat = look.box(Color(look.ACCENT, 0.16) if is_chosen else Color.TRANSPARENT, 8, 6)
	var lit: StyleBoxFlat = look.box(Color(look.ACCENT, 0.24) if is_chosen else Color(1, 1, 1, 0.06), 8, 6)
	if is_chosen:
		for box in [plain, lit]:
			box.border_width_left = 3
			box.border_color = look.ACCENT
	row.add_theme_stylebox_override("panel", plain)
	row.custom_minimum_size.x = lines.room()
	var words: VBoxContainer = look.column(1)
	row.add_child(words)
	var is_off: bool = mission._yes(mission.entry(id).get("off"))
	var about: String = say("mission.off") if is_off else say("trigger.in_stage", {"stage": mission.shown("stage", mission.entry(id).stage)}) if mission.entry(id).get("stage") is String else ""
	var repeat: Variant = mission.entry(id).get("repeat")
	if repeat is Dictionary:
		var rest: String = str(repeat.rest) if repeat.get("rest") is String else ""
		var often: String = say("trigger.up_to", {"count": int(repeat.most) if repeat.most is float else repeat.most}) if repeat.has("most") else say("trigger.again_after", {"time": rest}) if rest != "" else say("trigger.again")
		about = often if about == "" else about + "   ·   " + often
	var title: Label = look.paragraph(mission.title(id) + ("   ·   " + about if about != "" else ""), 1, 15, look.SOFT if is_off else look.INK, 600)
	var ran: String = window.last_try.of(id)
	if ran == "":
		words.add_child(title)
	else:
		var top: HBoxContainer = look.row(10)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		top.add_child(look.label(ran, 13, look.WARN if window.last_try.never_ran(id) and window.last_try.was_won() else look.FAINT))
		words.add_child(top)
	if window.helper_mark(id) != "":
		words.add_child(look.label(window.helper_mark(id), 13, window._marks.ON_DARK, 560))
	words.add_child(window.leads.told(id, 14, 4))
	for f in window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id).slice(0, 1):
		words.add_child(look.paragraph(f.text, 1, 13, look.THEIRS if f.level == "error" else look.WARN))
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.mouse_entered.connect(func() -> void: row.add_theme_stylebox_override("panel", lit))
	row.mouse_exited.connect(func() -> void: row.add_theme_stylebox_override("panel", plain))
	row.gui_input.connect(_on_row.bind(id, row))
	return row


func _on_row(event: InputEvent, id: String, row: Control) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			if not id in desk.chosen:
				desk.choose.call_deferred([id])
			window.open_entry_menu.call_deferred(row.get_global_transform() * event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			window._let_go()
			_go_on(0)                    # dragging needs all of them
			_from = id
			_from_at = row.get_global_transform() * event.position
		elif event.button_index == MOUSE_BUTTON_LEFT and _from != "":
			var to := _drop
			_from = ""
			_drop = {}
			lines._mark.visible = false
			if not to.is_empty():
				mission.move_triggers.call_deferred(desk.chosen if id in desk.chosen else [id], to.folder, to.before)
			elif event.shift_pressed:
				window.choose_up_to.call_deferred(id)
			elif event.ctrl_pressed:
				desk.choose_also.call_deferred(id)
			else:
				desk.choose.call_deferred([id])
	elif event is InputEventMouseMotion and _from != "" and _wanted == "":
		var at: Vector2 = row.get_global_transform() * event.position
		if at.distance_to(_from_at) > 6.0 or not _drop.is_empty():
			_drop = _gap_at(at)
			_show_mark()


## Where a trigger goes that is let go here: before which other one ("" for the end) and into which folder.
func _gap_at(at: Vector2) -> Dictionary:
	var best := {}
	var near := INF
	for i in _rows.size():
		var one: Dictionary = _rows[i]
		var r: Rect2 = one.row.get_global_rect()
		var next: String = _rows[i + 1].id if i + 1 < _rows.size() and _rows[i + 1].folder == one.folder else ""
		if one.id != "" and absf(at.y - r.position.y) < near:
			near = absf(at.y - r.position.y)
			best = {"folder": one.folder, "before": one.id, "y": r.position.y}
		if absf(at.y - r.end.y) < near:
			near = absf(at.y - r.end.y)
			best = {"folder": one.folder, "before": next, "y": r.end.y}
	return best


func _show_mark() -> void:
	lines._mark.visible = not _drop.is_empty()
	if lines._mark.visible:
		lines._mark.global_position = Vector2(_into.get_global_rect().position.x, _drop.y - 1)
		lines._mark.size = Vector2(lines.room(), 3)
