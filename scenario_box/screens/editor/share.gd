extends RefCounted
## The sheet behind "Share it": who made it, which version, what is new. Then it makes the .zip and the text for its page.
## The .zip goes into `shared` beside the maker's own scenarios. Nothing is sent anywhere, and nothing is opened.

const NEWS := 300
const ABOUT := 300
const NUMBER := "^\\d{1,7}$"

var window: CanvasLayer
var load_part: Callable
var box_version := ""

var _fields := {}
var _warn: Label
var _unfold := Callable()        # shows what is folded away at the first time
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
	# Players read it on the Scenarios page. Of several missions each has its own, which is written there.
	var asks_about: bool = "about" in about.hints and about.all == 1
	if asks_about:
		_field(all, "what", "", ABOUT)
	# The first file mostly goes to a friend, who needs neither a number nor a page.
	var number: int = load_part.call("format/library.gd").page_number(_reader, _id())
	var more: VBoxContainer = window.look.column(12)
	if before == "" and number == 0 and version == "0.1":
		more.visible = false
		var unfold: Button = window.parts.button(_say("more"), Callable(), "down")
		unfold.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		unfold.pressed.connect(func() -> void:
			more.visible = true
			unfold.visible = false)
		all.add_child(unfold)
		_unfold = func() -> void:
			more.visible = true
			unfold.visible = false
	else:
		_unfold = Callable()
	all.add_child(more)
	_field(more, "version", version, 24)
	if before != "":
		more.add_child(window.look.label(_say("last", {"version": before}), 13, window.look.FAINT))
	var changes: Dictionary = _reader.pack.changes if _reader.pack.get("changes") is Dictionary else {}
	if before != "" or not changes.is_empty():
		_field(more, "news", _reader.words(changes.get(version, "")) if changes.get(version, "") is String else "", NEWS)
	_field(more, "page", str(number) if number > 0 else "", 7)
	for hint in about.hints:
		if hint != "author" and not (hint == "about" and asks_about):
			all.add_child(window.look.paragraph("·  " + _say("hint." + hint), 3, 13, window.look.SOFT))
	_warn = window.look.paragraph("", 3, 14, window.look.WARN)
	_warn.visible = false
	all.add_child(_warn)
	var row: HBoxContainer = window.look.row(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(window.parts.button(window._say("pick.cancel"), window._drop_sheet))
	row.add_child(window.parts.main_button(_say("make"), _take))
	all.add_child(row)
	_fields.author.grab_focus()


func _field(into: Control, key: String, text: String, most: int) -> void:
	var field: LineEdit = window.parts.field(text, Callable(), _say(key + ".empty"), most)
	field.custom_minimum_size.x = 330
	field.text_submitted.connect(_go_on.bind(key).unbind(1))
	field.set_meta("id", key)
	_fields[key] = field
	into.add_child(window.parts.pair(_say(key), field))


# Enter goes to the next empty field that players will miss, before it makes the file.
func _go_on(from: String) -> void:
	for key in ["name", "author", "what"]:
		if from in ["name", "author"] and _fields[from].text.strip_edges() == "":
			break                    # that one is needed, and it says so
		if key != from and key in _fields and _fields[key].text.strip_edges() == "":
			_fields[key].grab_focus()
			_fields[key].edit.call_deferred()
			return
	_take()


func _take() -> void:
	var said := {}
	for key in _fields:
		said[key] = window.look.plain(_fields[key].text, NEWS)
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
	if said.page != "" and RegEx.create_from_string(NUMBER).search(said.page) == null:
		return _no("why.page", "page")
	if said.get("what", "") != "":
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
	_print = packer.print_of(_reader)
	var all := _kept("shared.json")
	all[_id()] = {"version": said.version, "print": _print}
	_keep("shared.json", all)
	_keep("maker.json", {"name": said.author})
	_done(path, text, _say("letter", {"name": said.name, "author": said.author, "file": path.get_file()}))


func _no(key: String, field: String, values := {}) -> void:
	_warn.text = _say(key, values)
	_warn.visible = true
	if not _fields[field].is_visible_in_tree() and _unfold.is_valid():
		_unfold.call()
	_fields[field].grab_focus()
	# After Enter a field has the focus, but takes no letters until this.
	_fields[field].edit.call_deferred()


# Into mod.json and pack.json of the maker's own scenario. What else stands there stays.
func _write(said: Dictionary) -> bool:
	var files: RefCounted = window.files
	var mod := _json("mod.json")
	mod.merge({"id": _id(), "name": said.name, "version": said.version, "author": said.author}, true)
	if not mod.get("depends") is Array:
		mod["depends"] = ["scenario_box"]
	if not mod.get("description") is String or mod.description == "":
		mod["description"] = "A scenario for The Scenario Box."
	var pack: Dictionary = _reader.pack.duplicate(true)
	if box_version != "":
		pack["needs_box"] = box_version
	if said.get("news", "") != "":
		if not pack.get("changes") is Dictionary:
			pack["changes"] = {}
		pack.changes[said.version] = said.news
	var pages: Dictionary = pack.pages if pack.get("pages") is Dictionary else {}
	if said.page != "" and int(said.page) > 0:
		pages[_id()] = int(said.page)
	else:
		pages.erase(_id())
	if pages.is_empty():
		pack.erase("pages")
	else:
		pack["pages"] = pages
	return files._write(files.folder, "mod.json", mod) and files._write(files.folder, "pack.json", pack)


func _done(path: String, text: String, letter: String) -> void:
	var all := _sheet(_say("done"))
	all.add_child(window.look.paragraph(path.get_file(), 2, 17, window.look.INK, 600))
	all.add_child(window.look.paragraph(_say("done_text"), 6, 15, window.look.SOFT))
	# What a friend has to do with it, ready to be sent along.
	var card: PanelContainer = window.look.told()
	var inside: VBoxContainer = window.look.column(10)
	inside.add_child(window.look.paragraph(letter, 8, 14, window.look.INK))
	card.add_child(inside)
	all.add_child(card)
	for one in [["copy_letter", letter, "letter_copied", inside], ["copy_page", text, "page_copied", all]]:
		var copy: Button = window.parts.button(_say(one[0]), func() -> void:
			DisplayServer.clipboard_set(one[1])
			window.toast(_say(one[2]), 5.0))
		copy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		one[3].add_child(copy)
	all.add_child(window.look.gap(4))
	var row: HBoxContainer = window.look.row(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(window.parts.button(window._say("close"), window._drop_sheet))
	row.add_child(window.parts.main_button(_say("copy_path"), copy_path.bind(path)))
	all.add_child(row)


## Copied, not opened: nothing in the Box starts a program, and mod checks ask players about calls that can.
func copy_path(path: String) -> void:
	var full := ProjectSettings.globalize_path(path)
	DisplayServer.clipboard_set(full.replace("/", "\\") if OS.get_name() == "Windows" else full)
	window.toast(_say("copied"))


func _sheet(title: String) -> VBoxContainer:
	window._drop_sheet()
	window._sheet = window._over()
	return window._sheet_inside(title, "")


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
