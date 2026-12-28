extends RefCounted
## "New scenario": its name, and what to begin with. That is an empty mission, one with a guide beside it (`guided.gd`), or a
## half-finished one from `starters`. It also puts a mission on the map that was chosen for it, with `edit/fit.gd`.

const LANDS := "edit/lands.json"
const STARTERS := "starters"

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var desk: RefCounted:
	get: return window.desk
## edit/fit.gd
var fit: RefCounted:
	get:
		if fit == null:
			fit = window.late.call("edit/fit.gd").new()
			fit.map_data = desk.map_data
			fit.lands = _lands
		return fit
var _lands := []
var _home := ""
var _chosen := ""
var _usual := ""                # the name for an empty mission
var _suggested := ""            # the name that we put there. What the maker typed is never replaced.


func say(key: String, values := {}) -> String:
	return look.say("map.begin." + key, values)


## `home` is the folder of the mod.
func setup(home: String) -> void:
	var file := home.path_join(LANDS)
	var lands: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	_lands = lands.get("lands", []) if lands is Dictionary else []
	_home = home


## What can be begun with: [[name, title, about], ...]. "" is the empty mission, "guided" the one with a guide.
func choices() -> Array:
	var out := [["", say("empty"), say("empty_about")], ["guided", say("guided"), say("guided_about")]]
	for one in window.files.in_folders([_home.path_join(STARTERS)]):
		out.append([one.name, one.title, one.about])
	return out


func open(chosen := "") -> void:
	window._drop_sheet()
	window._sheet = window._over()
	var all: VBoxContainer = window._sheet_inside(look.say("map.new.title"), "")
	all.custom_minimum_size.x = 640
	_chosen = chosen
	# Only one is the first.
	var has_some: bool = DirAccess.dir_exists_absolute(window.files.mine) and not DirAccess.get_directories_at(window.files.mine).is_empty()
	_usual = look.say("map.start.new" if has_some else "map.new.name")
	_suggested = _usual
	var field: LineEdit = parts.field(_suggested, Callable(), "", 60)
	field.custom_minimum_size.y = 38
	all.add_child(field)
	all.add_child(look.gap(4))
	all.add_child(look.heading(say("with")))
	var rows: VBoxContainer = look.column(4)
	var scroll: ScrollContainer = parts.scroll(rows)
	all.add_child(scroll)
	var group := ButtonGroup.new()
	for one in choices():
		rows.add_child(_row(one, group, field))
	# All of them, as far as the window is high enough.
	scroll.custom_minimum_size.y = minf(rows.get_combined_minimum_size().y, window._root.size.y - 300.0)
	all.add_child(look.gap(4))
	var take := func() -> void:
		var title: String = look.plain(field.text, 60)
		if title == "":
			field.grab_focus()
			return
		window._drop_sheet()
		make(title, _chosen)
	field.text_submitted.connect(func(_t: String) -> void: take.call())
	var foot: HBoxContainer = look.row(8)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(parts.button(look.say("map.pick.cancel"), window._drop_sheet))
	foot.add_child(parts.main_button(look.say("map.new.go"), take))
	all.add_child(foot)
	field.grab_focus()
	field.select_all()


func _row(one: Array, group: ButtonGroup, field: LineEdit) -> Button:
	var made: Button = parts.toggle("", group)
	made.custom_minimum_size.y = 50
	made.button_pressed = one[0] == _chosen
	made.set_meta("begin", one[0])
	var text: VBoxContainer = look.column(1)
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.offset_left = 14
	text.offset_right = -14
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_child(look.paragraph(one[1], 1, 15, look.INK, 600))
	text.add_child(look.paragraph(one[2], 1, 13, look.SOFT))
	made.add_child(text)
	made.pressed.connect(func() -> void:
		_chosen = one[0]
		if field.text == _suggested:
			_suggested = one[1] if not one[0] in ["", "guided"] else _usual
			field.text = _suggested
		field.grab_focus()
		if field.text == _suggested:
			field.select_all())
	return made


## A new scenario called `title`. The map picker opens by itself, because there is no map yet.
func make(title: String, from := "") -> void:
	var scenario: Dictionary = window.files.fresh(title)
	if not from in ["", "guided"]:
		var pack: RefCounted = window.files.reader(_home.path_join(STARTERS))
		if pack == null or not pack.scenarios.has(from):
			window.ask_people(look.say("map.open.broken"), say("gone"), [[look.say("map.close"), Callable()]])
			return
		var half: Dictionary = pack.scenarios[from].duplicate(true)
		# These speak of the half-finished mission, not of what the maker makes of it.
		for key in ["about", "note"]:
			half.erase(key)
		half.merge({"title": title, "map": {"code": ""}}, true)
		scenario = half
	window.work_on(scenario, false)
	if from == "guided":
		window.guided.start()


# --- On the map ----------------------------------------------------------------------------------

static func has_no_map(scenario: Dictionary) -> bool:
	var map: Variant = scenario.get("map")
	var code := str(map.get("code", "")) if map is Dictionary else ""
	return code == "" or code.begins_with("NOT-CHOSEN")


## Is there anything that lies somewhere?
func has_things() -> bool:
	return not fit._things(desk.edits.scenario).is_empty()


## Moves everything to where it fits on this map. `inside`: as part of the step that is open in `edits`, not as one of its own.
## Says how it went, or "" if there was nothing to put anywhere.
func put_on_map(survey: Dictionary, inside := false) -> String:
	var made: Dictionary = fit.fit(desk.edits.scenario, survey)
	if made.is_empty() or made.entries.is_empty():
		return ""
	if not inside:
		desk.edits.begin(say("put"))
	for id in made.entries:
		var fields := {}
		for key in ["at", "path", "points", "facing"]:
			if made.entries[id].has(key):
				fields[key] = made.entries[id][key]
		desk.edits.change(id, fields)
	if not inside:
		desk.edits.finish()
	if made.missed.is_empty():
		return say("done")
	return say("done_partly", {"what": ", ".join(made.missed.slice(0, 4).map(desk.title_of))})
