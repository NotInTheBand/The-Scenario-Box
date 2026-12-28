extends RefCounted
## The sheet behind "Publish": who made it, what it is about, a picture, which version, what is new. Then it makes the .zip and the
## text for its page, and says step by step how they get onto Nexus Mods. From there others install it like any mod.
## All of it goes into `shared` beside the maker's own scenarios. Nothing is sent anywhere, and nothing is opened.

const NEWS := 300
const ABOUT := 600
const PICTURE := 1920              # pixels of the longer side. Enough for a page, and a file that is quick to upload
const NOTHING_SAID := "A scenario for The Scenario Box."      # in mod.json until the maker has said something
const MOST_PICTURE := 32 * 1024 * 1024
const NUMBER := "^\\d{1,7}$"

var window: CanvasLayer
var load_part: Callable
var box_version := ""

var _fields := {}
var _warn: Label
var _about := ""                 # what the field said at first: only a change is written
var _picture_name: Label
var _asked: FileDialog
var _last_folder := ""
var _reader: RefCounted
var _print := ""


func folder() -> String:
	return window.files.mine.get_base_dir().path_join("shared")


## What isn't saved is saved first, because the file is made from what is on the disk.
func open() -> void:
	window.finish_writing()
	if not window.is_saved() or not window.files.is_mine():
		window.save(_ask)
	else:
		_ask()


func _ask() -> void:
	_reader = window.files.reader(window.files.folder)
	if _reader == null:
		window.toast(_say("why.read"), 6.0)
		return
	var versions: GDScript = load_part.call("share/versions.gd")
	var card: Dictionary = _card()
	var packer: RefCounted = _packer()
	var about: Dictionary = packer.look(_reader)
	_print = packer.print_of(_reader)
	var last := _last()
	var version: String = card.version if versions.is_good(card.version) else "0.1"
	var before: String = last.get("version", "")
	# People who have the last one only notice a new one by its number.
	if before != "" and last.get("print") != _print and versions.compare(version, before) <= 0:
		version = versions.next(before)

	var all := _sheet(_say("title"))
	var missing: Array = window.first_steps.missing() if about.all == 1 else []
	if about.stops > 0 and not missing.is_empty():
		all.add_child(window.look.paragraph(_say("stops_new", {"what": ", ".join(missing)}), 5, 15, window.look.WARN))
	elif about.stops > 0:
		all.add_child(window.look.paragraph(_say("stops_one" if about.all == 1 else "stops", {"count": about.stops, "all": about.all}), 4, 15, window.look.WARN))
	_fields = {}
	_field(all, "name", card.name, 60)
	_field(all, "author", card.author if card.author != "" else str(_kept("maker.json").get("name", "")), 60)
	# Of a single mission it is what players read on the Scenarios page. Several have one each, and this is about all of them.
	_about = _said_about(about.all == 1)
	var what: TextEdit = window.parts.speech(_about, func(_now: String) -> void: pass, _go_on.bind("what"), _say("what.empty"), ABOUT)
	_about = what.text
	_take_in(all, "what", what)
	_picture_row(all)
	_field(all, "version", version, 24)
	if before != "":
		all.add_child(window.look.label(_say("last", {"version": before}), 13, window.look.FAINT))
	var changes: Dictionary = _reader.pack.changes if _reader.pack.get("changes") is Dictionary else {}
	if before != "" or not changes.is_empty():
		_field(all, "news", _reader.words(changes.get(version, "")) if changes.get(version, "") is String else "", NEWS)
	# There is no page before the first upload, so nobody is asked for one then.
	var number := _page()
	if before != "" or number > 0:
		_field(all, "page", str(number) if number > 0 else "", 7)
	for hint in about.hints:
		if hint != "author" and not (hint == "about" and about.all == 1):
			all.add_child(window.look.paragraph("·  " + _say("hint." + hint), 3, 13, window.look.SOFT))
	_warn = window.look.paragraph("", 3, 14, window.look.WARN)
	_warn.visible = false
	var under := _foot(all)
	under.add_child(_warn)
	var row: HBoxContainer = window.look.row(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(window.parts.button(window._say("pick.cancel"), window._drop_sheet))
	row.add_child(window.parts.main_button(_say("make"), _take))
	under.add_child(row)
	_fields.author.grab_focus()


func _field(into: Control, key: String, text: String, most: int) -> void:
	var field: LineEdit = window.parts.field(text, Callable(), _say(key + ".empty"), most)
	field.text_submitted.connect(_go_on.bind(key).unbind(1))
	_take_in(into, key, field)


func _take_in(into: Control, key: String, field: Control) -> void:
	field.custom_minimum_size.x = 330
	field.set_meta("id", key)
	_fields[key] = field
	into.add_child(window.parts.pair(_say(key), field))


# What it is about, as it stands in the files. For several missions a first draft, until the maker has said something.
func _said_about(is_one: bool) -> String:
	if is_one and not _reader.scenarios.is_empty():
		return _reader.words(_reader.scenarios.values()[0].get("about", "")).strip_edges()
	var said = _json("mod.json").get("description", "")
	return said if said is String and not said.strip_edges() in ["", NOTHING_SAID] else _packer().about_all(_reader)


func _page() -> int:
	return load_part.call("format/library.gd").page_number(_reader, _id())


# Enter goes to the next empty field that players will miss, before it makes the file.
func _go_on(from: String) -> void:
	for key in ["name", "author", "what"]:
		if from in ["name", "author"] and _fields[from].text.strip_edges() == "":
			break                    # that one is needed, and it says so
		if key != from and key in _fields and _fields[key].text.strip_edges() == "":
			_stand_in(_fields[key])
			return
	_take()


func _take() -> void:
	var said := {}
	for key in _fields:
		said[key] = window.look.plain(_fields[key].text, ABOUT if key == "what" else NEWS).strip_edges()
	var versions: GDScript = load_part.call("share/versions.gd")
	var before: String = _last().get("version", "")
	if said.name == "":
		return _no("why.name", "name")
	if said.author == "":
		return _no("why.author", "author")
	if not versions.is_good(said.version):
		return _no("why.version", "version")
	if before != "" and _last().get("print") != _print and versions.compare(said.version, before) <= 0:
		return _no("why.old_version", "version", {"version": before, "next": versions.next(before)})
	if said.get("page", "") != "" and RegEx.create_from_string(NUMBER).search(said.page) == null:
		return _no("why.page", "page")
	# Only a change: a text that stands in the files for texts would lose its translations.
	if said.what != _about.strip_edges() and _reader.scenarios.size() == 1:
		window.desk.edits.set_part(["about"], said.what)
		window.save(_make.bind(said))
	else:
		_make(said)


func _make(said: Dictionary) -> void:
	_reader = window.files.reader(window.files.folder)
	if _reader == null:
		return _no("why.read", "name")
	if not _write(said):
		return _no("why.write", "name")
	var packer: RefCounted = _packer()
	_reader = window.files.reader(window.files.folder)
	var path: String = packer.make(_reader, folder()) if _reader != null else ""
	if path == "":
		return _no("why." + (packer.why if packer.why != "" else "read"), "name")
	var text: String = packer.page_text(_reader)
	var beside := FileAccess.open(path.get_basename() + "-page.txt", FileAccess.WRITE)
	if beside != null:
		beside.store_string(text)
		beside.close()
	var picture := ""
	if has_picture():
		picture = path.get_basename() + ".png"
		if DirAccess.copy_absolute(_picture_path(), picture) != OK:
			picture = ""
	_print = packer.print_of(_reader)
	var all := _kept("shared.json")
	all[_id()] = {"version": said.version, "print": _print}
	_keep("shared.json", all)
	_keep("maker.json", {"name": said.author})
	_done(path, text, picture)


func _no(key: String, field: String, values := {}) -> void:
	_warn.text = _say(key, values)
	_warn.visible = true
	_stand_in(_fields[field])


func _stand_in(field: Control) -> void:
	field.grab_focus()
	# After Enter a line has the focus, but takes no letters until this.
	if field is LineEdit:
		field.edit.call_deferred()


# Into mod.json and pack.json of the maker's own scenario. What else stands there stays.
func _write(said: Dictionary) -> bool:
	var files: RefCounted = window.files
	var mod := _json("mod.json")
	mod.merge({"id": _id(), "name": said.name, "version": said.version, "author": said.author}, true)
	if not mod.get("depends") is Array:
		mod["depends"] = ["scenario_box"]
	# Mod managers show it. One that somebody wrote there by hand stays, unless this window has been asked to change it.
	var was: Variant = mod.get("description")
	var packer := _packer()
	if not was is String or was in ["", NOTHING_SAID, packer.short_of(_about)] or _reader.scenarios.size() != 1:
		mod["description"] = NOTHING_SAID if said.what == "" else said.what if _reader.scenarios.size() != 1 else packer.short_of(said.what)
	var pack: Dictionary = _reader.pack.duplicate(true)
	if box_version != "":
		pack["needs_box"] = box_version
	if said.get("news", "") != "":
		if not pack.get("changes") is Dictionary:
			pack["changes"] = {}
		pack.changes[said.version] = said.news
	var pages: Dictionary = pack.pages if pack.get("pages") is Dictionary else {}
	if int(said.get("page", "")) > 0:
		pages[_id()] = int(said.page)
	elif said.has("page"):
		pages.erase(_id())
	if pages.is_empty():
		pack.erase("pages")
	else:
		pack["pages"] = pages
	return files._write(files.folder, "mod.json", mod) and files._write(files.folder, "pack.json", pack)


func _done(path: String, text: String, picture: String) -> void:
	var all := _sheet(_say("done"))
	all.add_child(window.look.paragraph(path.get_file(), 2, 17, window.look.INK, 600))
	all.add_child(window.look.paragraph(_say("done_text"), 6, 15, window.look.SOFT))
	all.add_child(window.look.gap(2))
	var is_new := _page() == 0
	all.add_child(window.look.paragraph(_say("nexus" if is_new else "nexus_again"), 2, 16, window.look.INK, 600))
	var needs: Array = ["The Scenario Box", "DefiladeSE"] + load_part.call("share/shelf.gd").card(window.files.folder).needs
	var steps := []
	if is_new:
		steps = [["step.begin", {}, ""], ["step.text", {}, "page"], ["step.picture" if picture != "" else "step.no_picture", {"file": picture.get_file()}, ""],
			["step.file", {"file": path.get_file()}, "path"], ["step.needs", {"needs": ", ".join(needs)}, ""], ["step.number", {}, ""]]
	else:
		steps = [["step.open", {"page": load_part.call("format/library.gd").address(_page())}, ""], ["step.new_file", {"file": path.get_file()}, "path"], ["step.new_text", {}, "page"]]
	var i := 0
	for step in steps:
		i += 1
		_step(all, i, _say(step[0], step[1]), step[2], path, text)
	all.add_child(window.look.gap(4))
	all.add_child(window.look.paragraph(_say("friend"), 2, 16, window.look.INK, 600))
	# What a friend has to do with it, ready to be sent along.
	var card := _card()
	var letter := _say("letter", {"name": card.name, "author": card.author, "file": path.get_file()})
	var box: PanelContainer = window.look.told()
	var inside: VBoxContainer = window.look.column(10)
	inside.add_child(window.look.paragraph(letter, 10, 14, window.look.INK))
	inside.add_child(_copy("copy_letter", letter, "letter_copied"))
	box.add_child(inside)
	all.add_child(box)
	var row: HBoxContainer = window.look.row(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(window.parts.main_button(window._say("close"), window._drop_sheet))
	_foot(all).add_child(row)


func _step(into: Control, number: int, says: String, copies: String, path: String, text: String) -> void:
	var row: HBoxContainer = window.look.row(10)
	var at: Label = window.look.label("%d." % number, 14, window.look.FAINT)
	at.custom_minimum_size.x = window.look.px(16)
	at.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(at)
	var inside: VBoxContainer = window.look.column(6)
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.add_child(window.look.paragraph(says, 6, 14, window.look.INK))
	if copies == "page":
		inside.add_child(_copy("copy_page", text, "page_copied"))
	elif copies == "path":
		var copy: Button = window.parts.button(_say("copy_path"), copy_path.bind(path))
		copy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		inside.add_child(copy)
	row.add_child(inside)
	into.add_child(row)


func _copy(key: String, what: String, says: String) -> Button:
	var copy: Button = window.parts.button(_say(key), func() -> void:
		DisplayServer.clipboard_set(what)
		window.toast(_say(says), 5.0))
	copy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return copy


# --- The picture for the page. It stays on this PC, beside the .zip, and isn't part of the pack.

func _picture_path() -> String:
	return folder().path_join(_id() + "-picture.png")


func has_picture() -> bool:
	return FileAccess.file_exists(_picture_path())


func _picture_row(into: Control) -> void:
	var row: HBoxContainer = window.look.row(8)
	row.custom_minimum_size.x = 330
	_picture_name = window.look.label("", 14, window.look.SOFT)
	_picture_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picture_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_picture_name)
	row.add_child(window.parts.button(_say("picture.choose"), ask_for_picture))
	into.add_child(window.parts.pair(_say("picture"), row))
	_name_picture()


func _name_picture() -> void:
	_picture_name.text = _say("picture.there" if has_picture() else "picture.none")


func ask_for_picture() -> void:
	if is_instance_valid(_asked):
		_asked.queue_free()
	_asked = FileDialog.new()
	_asked.access = FileDialog.ACCESS_FILESYSTEM
	_asked.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_asked.title = _say("picture.choose")
	_asked.filters = ["*.png, *.jpg, *.jpeg"]
	_asked.current_dir = _last_folder if _last_folder != "" else OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	_asked.file_selected.connect(take_picture)
	window.add_child(_asked)
	_asked.popup_centered_clamped(Vector2i(900, 600), 0.9)


## Takes over a picture from the maker's PC, made smaller if it is very large. True if it could be read.
func take_picture(path: String) -> bool:
	_last_folder = path.get_base_dir()
	var size := FileAccess.get_size(path) if FileAccess.file_exists(path) else 0
	var image: Image = null
	if size > 0 and size <= MOST_PICTURE:
		image = load_part.call("format/media.gd").image_from(FileAccess.get_file_as_bytes(path))
	if image != null:
		var most := maxi(image.get_width(), image.get_height())
		if most > PICTURE:
			var now := Vector2i((Vector2(image.get_size()) * PICTURE / most).round()).max(Vector2i.ONE)
			image.resize(now.x, now.y, Image.INTERPOLATE_LANCZOS)
		DirAccess.make_dir_recursive_absolute(folder())
	var good := image != null and image.save_png(_picture_path()) == OK
	if is_instance_valid(_warn):
		_warn.text = "" if good else _say("why.picture")
		_warn.visible = not good
	if is_instance_valid(_picture_name):
		_name_picture()
	return good


## Copied, not opened: nothing in the Box starts a program, and mod checks ask players about calls that can.
func copy_path(path: String) -> void:
	var full := ProjectSettings.globalize_path(path)
	DisplayServer.clipboard_set(full.replace("/", "\\") if OS.get_name() == "Windows" else full)
	window.toast(_say("copied"))


# What doesn't fit into the window scrolls, and the buttons below it stay where they are.
func _sheet(title: String) -> VBoxContainer:
	window._drop_sheet()
	window._sheet = window._over()
	var all: VBoxContainer = window._sheet_inside(title, "")
	var view: ScrollContainer = window.look.scroll()
	view.size_flags_vertical = Control.SIZE_FILL
	var inside: VBoxContainer = window.look.column(12)
	inside.custom_minimum_size.x = 500
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(inside)
	all.add_child(view)
	var fit := func() -> void:
		view.custom_minimum_size = Vector2(516, minf(inside.get_combined_minimum_size().y, window._root.size.y - 230.0))
	inside.minimum_size_changed.connect(fit)
	window._sheet.resized.connect(fit)
	fit.call()
	return inside


func _foot(inside: Control) -> VBoxContainer:
	return inside.get_parent().get_parent()


func _packer() -> RefCounted:
	var made = load_part.call("share/packer.gd").new()
	made.load_part = load_part
	return made


func _card() -> Dictionary:
	return load_part.call("share/shelf.gd").card(window.files.folder)


func _id() -> String:
	return window.files.folder.get_file()


func _last() -> Dictionary:
	var last = _kept("shared.json").get(_id())
	return last if last is Dictionary and last.get("version") is String else {}


func _json(file: String) -> Dictionary:
	var json := JSON.new()
	return json.data if json.parse(FileAccess.get_file_as_string(window.files.folder.path_join(file))) == OK and json.data is Dictionary else {}


func _kept(file: String) -> Dictionary:
	var path := folder().path_join(file)
	var json := JSON.new()
	return json.data if FileAccess.file_exists(path) and json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary else {}


func _keep(file: String, data: Dictionary) -> void:
	window.files.writer.save(folder().path_join(file), data)


func _say(key: String, values := {}) -> String:
	return window._say("share." + key, values)
