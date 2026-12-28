extends CanvasLayer
## The sheet for adding a scenario: choose a file, see what is in it, say yes. It decides nothing: `look_at` and `add` go to
## main.gd, and `tell` brings what the shelf (share/shelf.gd) found. Everything named there comes from a stranger.

signal look_at(paths: Array)
## `chosen`: [[number of the pack, beside the one that is here], ...]
signal add(chosen: Array)
signal closed

const WIDE := 820.0
const MOST_SHOWN := 6
## What to do with each kind of find when the button is pressed. "same" is there already, and the rest is the player's choice.
const GOOD := ["new", "newer"]

var look: RefCounted
## Paths of scenarios that lie in the mods folder and don't work there yet.
var waiting := []

var _all: VBoxContainer
var _main: Button
var _found := {}
var _busy := false
var _picker: FileDialog


func _ready() -> void:
	layer = 54
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(look.shade(look.SHEET))
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var pane: PanelContainer = look.pane(36, look.ACCENT, Color(look.GLASS, 1.0))
	pane.custom_minimum_size.x = WIDE
	middle.add_child(pane)
	_all = look.column(14)
	pane.add_child(_all)
	if _found.is_empty() and not _busy:
		ask()


## The first step: which file.
func ask() -> void:
	_begin("add.title")
	_all.add_child(look.paragraph(look.say("add.how"), 4, 16, look.SOFT))
	if not waiting.is_empty():
		_all.add_child(look.gap(4))
		_all.add_child(look.paragraph(look.say("add.waiting_one" if waiting.size() == 1 else "add.waiting", {count = waiting.size(), file = str(waiting[0]).get_file()}), 3, 16, look.INK))
	_all.add_child(look.gap(8))
	var foot: HBoxContainer = look.row(14)
	foot.alignment = BoxContainer.ALIGNMENT_END
	_all.add_child(foot)
	if not waiting.is_empty():
		_main = _button(foot, "add.take_waiting", func() -> void: look_at.emit(waiting), true)
	var choose := _button(foot, "add.choose", _choose_file, waiting.is_empty())
	_main = choose if waiting.is_empty() else _main
	_button(foot, "add.close", func() -> void: closed.emit())
	_main.grab_focus.call_deferred()


## A big one is still being checked.
func wait() -> void:
	_found = {}
	_begin("add.looking")
	_all.add_child(look.paragraph(look.say("add.looking_help"), 4, 16, look.SOFT))
	_all.add_child(look.gap(8))
	var foot: HBoxContainer = look.row(14)
	foot.alignment = BoxContainer.ALIGNMENT_END
	_all.add_child(foot)
	_main = _button(foot, "add.stop", func() -> void: closed.emit())
	_main.grab_focus.call_deferred()


## What was in the files.
func tell(found: Dictionary) -> void:
	_found = found
	if _all == null:
		return
	var packs: Array = found.packs
	var had: bool = packs.all(func(p: Dictionary) -> bool: return p.change == "same")
	_begin("add.nothing" if packs.is_empty() else "add.already" if had else "add.found_one" if packs.size() == 1 else "add.found", {count = packs.size()})
	# As high as it needs to be, but the buttons stay on the screen.
	var list: VBoxContainer = look.column(20)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll: ScrollContainer = look.scroll()
	scroll.size_flags_vertical = Control.SIZE_FILL
	scroll.add_child(list)
	_all.add_child(scroll)
	var fit := func() -> void: scroll.custom_minimum_size.y = minf(list.get_combined_minimum_size().y, get_viewport().get_visible_rect().size.y * 0.6)
	list.minimum_size_changed.connect(fit)
	for pack in packs.slice(0, 1 if packs.size() == 1 else MOST_SHOWN):
		list.add_child(_about(pack, packs.size() == 1))
	if packs.size() > MOST_SHOWN:
		list.add_child(look.label(look.say("add.more", {count = packs.size() - MOST_SHOWN}), 15, look.FAINT))
	for wrong in found.wrong.slice(0, 4):
		var values: Dictionary = wrong.with.duplicate()
		for k in values:
			values[k] = look.plain(values[k], 80)
		list.add_child(look.paragraph("%s: %s" % [look.plain(wrong.file, 60), look.say("add.why." + wrong.why, values)], 7, 15, look.WARN))
	if found.wrong.size() > 4:
		list.add_child(look.label(look.say("add.more_wrong", {count = found.wrong.size() - 4}), 15, look.FAINT))
	_all.add_child(look.gap(8))
	var foot: HBoxContainer = look.row(14)
	foot.alignment = BoxContainer.ALIGNMENT_END
	_all.add_child(foot)
	_answers(foot, packs)
	fit.call()
	_main.grab_focus.call_deferred()


func _answers(foot: HBoxContainer, packs: Array) -> void:
	_main = null
	if packs.size() == 1:
		match packs[0].change:
			"new":
				_main = _button(foot, "add.yes" if packs[0].problems.is_empty() else "add.anyway", _add.bind([[0, false]]), true)
			"newer":
				_main = _button(foot, "add.update", _add.bind([[0, false]]), true)
			"changed":
				_main = _button(foot, "add.replace", _add.bind([[0, false]]), true)
			"other":
				_main = _button(foot, "add.beside", _add.bind([[0, true]]), true)
				_button(foot, "add.replace", _add.bind([[0, false]]))
			"older":
				# One in the mods folder would still count, because it is newer.
				if packs[0].had.place == "added":
					_main = _button(foot, "add.keep", func() -> void: closed.emit(), true)
					_button(foot, "add.older", _add.bind([[0, false]]))
	else:
		# Of several at once only what is clearly wanted. The others can be added one by one.
		var good := range(packs.size()).filter(func(i): return packs[i].change in GOOD)
		if not good.is_empty():
			_main = _button(foot, "add.yes_all" if good.size() == packs.size() else "add.yes_some", _add.bind(good.map(func(i): return [i, false])), true, {count = good.size()})
	if _main == null:
		_main = _button(foot, "add.other_file", ask, packs.is_empty())
	if packs.size() != 1 or packs[0].change != "older" or packs[0].had.place != "added":
		_button(foot, "add.no" if not packs.is_empty() else "add.close", func() -> void: closed.emit())


func _about(pack: Dictionary, alone: bool) -> Control:
	var out: VBoxContainer = look.column(10 if alone else 5)
	out.add_child(look.paragraph(_short(pack.name, 80), 2, 26 if alone else 18, look.INK, 660))
	var by: String = look.say("version.by" if pack.author != "" and pack.version != "" else "version.only" if pack.version != "" else "version.only_by" if pack.author != "" else "version.none",
		{version = look.plain(pack.version, 24), name = look.plain(pack.author, 60)})
	var made_by: Label = look.label(by, 14, look.ACCENT, 520)
	made_by.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	out.add_child(made_by)
	if alone and (pack.titles.size() > 1 or pack.titles.size() == 1 and pack.titles[0] != pack.name):
		out.add_child(look.paragraph(look.say("add.holds", {titles = ", ".join(pack.titles.slice(0, 8).map(func(t): return _short(t)))}), 3, 15, look.SOFT))
	if pack.change != "new":
		out.add_child(look.paragraph(look.say("add.change.%s%s" % [pack.change, ".mods" if pack.change == "older" and pack.had.place == "mods" else ""],
			{version = look.plain(pack.had.version if pack.had.version != "" else "?", 24), name = look.plain(pack.had.author, 60) if pack.had.author != "" else look.say("version.nobody")}), 4, 15, look.INK))
	if alone:
		for one in pack.news.slice(0, 3):
			out.add_child(look.heading(look.say("add.news", {version = one.version})))
			out.add_child(look.paragraph(one.text, 4, 15, look.SOFT))
	if pack.newer_box != "":
		_warn(out, look.say("add.newer_box", {version = pack.newer_box}))
	elif not pack.problems.is_empty():
		_warn(out, look.say("add.problem", {what = look.plain(pack.problems[0], 200)}))
	if not pack.lacks.is_empty():
		_warn(out, look.say("add.lacks", {mods = ", ".join(pack.lacks.map(func(m): return look.plain(m, 60)))}))
	return out


func _warn(into: Control, words: String) -> void:
	var made: PanelContainer = look.told(look.WARN)
	made.add_child(look.paragraph(words, 4, 15))
	into.add_child(made)


# Somebody else's title, and whether something of it is missing.
func _short(title: Variant, most := 60) -> String:
	var whole: String = look.plain(title)
	return whole if whole.length() <= most else look.plain(whole, most - 1) + "…"


## It couldn't be put there.
func failed() -> void:
	_begin("add.failed")
	_all.add_child(look.paragraph(look.say("add.why.disk"), 4, 16, look.WARN))
	_all.add_child(look.gap(8))
	_main = _button(_all, "add.close", func() -> void: closed.emit(), true)
	_main.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_main.grab_focus.call_deferred()


func _begin(title: String, values := {}) -> void:
	for child in _all.get_children():
		_all.remove_child(child)
		child.queue_free()
	_all.add_child(look.label(look.say(title, values), 28, look.INK, 700))


# The main one is made first and stands at the far right, as on every page of ours.
func _button(into: Control, key: String, does: Callable, main := false, values := {}) -> Button:
	var made: Button = look.button(look.say(key, values), main)
	made.set_meta("id", key)
	made.pressed.connect(does)
	into.add_child(made)
	into.move_child(made, 0)
	return made


# Once: a double click would add it twice.
func _add(chosen: Array) -> void:
	if _found.is_empty():
		return
	_found = {}
	add.emit(chosen)


# The system's own window for choosing a file. Where there is none, Godot's.
func _choose_file() -> void:
	var filters := PackedStringArray(["*.zip;" + look.say("add.files")])
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var here: WeakRef = weakref(self)
		var done := func(good: bool, paths: PackedStringArray, _filter: int) -> void:
			var sheet = here.get_ref()
			if good and not paths.is_empty() and sheet != null:
				sheet.look_at.emit(Array(paths))
		if DisplayServer.file_dialog_show(look.say("add.title"), "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, filters, done) == OK:
			return
	if _picker == null:
		_picker = FileDialog.new()
		_picker.access = FileDialog.ACCESS_FILESYSTEM
		_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		_picker.filters = filters
		_picker.title = look.say("add.title")
		_picker.files_selected.connect(func(paths: PackedStringArray) -> void: look_at.emit(Array(paths)))
		add_child(_picker)
	_picker.popup_centered(Vector2i(900, 600))


# Before the page behind it, which listens for the same keys. The buttons still get theirs.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and (_picker == null or not _picker.visible):
		get_viewport().set_input_as_handled()
		closed.emit()
