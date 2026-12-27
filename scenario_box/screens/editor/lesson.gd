extends RefCounted
## Beside a copy of one of our Demo Missions: what it is there to show, where to look, and what to change first. A press leads
## to the thing, and what to notice about it stands above its settings. Which demo a copy comes from is `demo` in its `desk`, which
## nothing else reads. The places are in examples/lessons.json, the words under `map.lesson` in text/.

const FILE := "examples/lessons.json"

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var mission: RefCounted:
	get: return window.mission

# name of a demo -> {"look": [ids], "try": [ids]}
var _known := {}
var _is_read := false


func say(key: String, with := {}) -> String:
	return look.say("map.lesson." + key, with)


## The demo that the open mission was copied from, or "".
func demo() -> String:
	var desk: Variant = window.desk.edits.scenario.get("desk")
	if not desk is Dictionary or not desk.get("demo") is String:
		return ""
	if not _is_read:
		_is_read = true
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(window.home.path_join(FILE)))
		if read is Dictionary:
			_known = read
	return desk.demo if _known.has(desk.demo) else ""


# Its rows: {"id", "words", "try"}. What the maker has deleted is left out.
func _rows(of: String) -> Array:
	var rows := []
	for part in ["look", "try"]:
		var ids: Array = _known[of][part]
		for i in ids.size():
			if mission.entry(ids[i]) != null:
				rows.append({"id": ids[i], "words": say("%s.%s%d" % [of, part, i + 1]), "try": part == "try"})
	return rows


func fill(all: VBoxContainer) -> void:
	var of := demo()
	if of == "":
		return
	var chosen: Array = window.desk.chosen
	if chosen.is_empty():
		if window.desk.work == "mission":
			_list(all, of)
	elif chosen.size() == 1 and window.desk.spots.is_empty():
		var rows := _rows(of)
		for i in rows.size():
			if rows[i].id == chosen[0]:
				return _one(all, rows, i)


func _list(all: VBoxContainer, of: String) -> void:
	var head: HBoxContainer = look.row(6)
	var title: Label = look.heading(say("title"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title)
	head.add_child(parts.button("", hide, "cross", say("hide_tip")))
	all.add_child(head)
	all.add_child(look.paragraph(look.say("page.demo_shows", {"what": look.say("page.demo." + of)}), 5, 14, look.INK))
	all.add_child(look.paragraph(say("about"), 4, 13, look.FAINT))
	var rows := _rows(of)
	for tries in [false, true]:
		var some := rows.filter(func(row: Dictionary) -> bool: return row.try == tries)
		if some.is_empty():
			continue
		all.add_child(look.label(say("try" if tries else "look"), 13, look.SOFT))
		for row: Dictionary in some:
			all.add_child(_link(row))
	_end(all)


func _one(all: VBoxContainer, rows: Array, at: int) -> void:
	var row: Dictionary = rows[at]
	var looks := rows.filter(func(one: Dictionary) -> bool: return not one.try).size()
	all.add_child(look.label(say("place_try") if row.try else say("place", {"at": at + 1, "all": looks}), 13, look.ACCENT))
	all.add_child(look.paragraph(row.words, 8, 14, look.INK))
	var ways := HFlowContainer.new()
	ways.add_theme_constant_override("h_separation", 6)
	ways.add_theme_constant_override("v_separation", 6)
	ways.add_child(parts.button(say("back"), func() -> void: window.desk.choose([])))
	if at + 1 < rows.size():
		ways.add_child(parts.button(say("next"), func() -> void: window.choose_thing(rows[at + 1].id), "right"))
	all.add_child(ways)
	_end(all)


func _end(all: VBoxContainer) -> void:
	all.add_child(look.gap(2))
	all.add_child(look.rule())
	all.add_child(look.gap(2))


func _link(row: Dictionary) -> Button:
	var title: String = "%s: %s" % [_kind(row.id), mission.title(row.id)]
	var button: Button = parts.button(title, func() -> void: window.choose_thing(row.id), "", look.plain(row.words, 400))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _kind(id: String) -> String:
	var part: String = mission.part_of(id)
	if part == "values":
		var type: String = str(mission.entry(id).get("type"))
		return look.say("map.value." + (type if type in ["number", "word"] else "switch"))
	return look.say("map.one." + ("route" if mission.row_of(id) == "routes" else mission.ONES[part]))


## The copy is an ordinary mission from now on. Undo brings the hints back.
func hide() -> void:
	window.desk.edits.set_part(["desk", "demo"], null)
