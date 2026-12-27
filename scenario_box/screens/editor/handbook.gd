extends RefCounted
## The maker's guide inside the editor (F1, or "?" at the top). It opens at the chapter for what the maker is doing. The text
## is `makers-guide.md`, the same that can be read outside, so nothing is written twice.
##
## It knows only as much of that way of writing as the guide uses: headings, paragraphs, lists and tables of two columns.
## `<!-- here: goals, talks -->` under a chapter's heading names the rows on the left for which it opens.

const FILE := "makers-guide.md"
const WIDE := Vector2(900, 640)

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts

var chapters := []              # [{"title", "here": [...], "blocks": [[kind, text], ...]}]
var at := 0

var _over: Control
var _list: VBoxContainer
var _page: VBoxContainer
var _scroll: ScrollContainer
var _find: LineEdit


func say(key: String, values := {}) -> String:
	return look.say("map.book." + key, values)


func setup(home: String) -> void:
	var file := home.path_join(FILE)
	chapters = read(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else []


func is_open() -> bool:
	return _over != null


func over() -> Control:
	return _over


## `where`: a row on the left, or "start", "picker", "guided". Without one: what the maker is doing now.
func open(where := "") -> void:
	if chapters.is_empty():
		return window.toast(say("missing"))
	close()
	at = chapter_for(where if where != "" else here())
	_over = window._over()
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.add_child(middle)
	var pane: PanelContainer = parts.floating()
	pane.custom_minimum_size = WIDE.min(window._root.size - Vector2(40, 40))
	middle.add_child(pane)
	var halves: HBoxContainer = look.row(0)
	pane.add_child(halves)
	var left: PanelContainer = parts.sheet("right")
	left.custom_minimum_size.x = 250
	halves.add_child(left)
	var side: VBoxContainer = look.column(8)
	left.add_child(parts.padded(side, 14, 18, 12, 12))
	side.add_child(look.label(say("title"), 18, look.INK, 640))
	_find = parts.field("", Callable(), say("find"))
	_find.text_changed.connect(func(_t: String) -> void: _found())
	side.add_child(_find)
	_list = look.column(1)
	side.add_child(parts.scroll(_list))
	var right: VBoxContainer = look.column(0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(right)
	_page = look.column(10)
	_scroll = parts.scroll(parts.padded(_page, 30, 24, 26, 24))
	right.add_child(_scroll)
	var foot: HBoxContainer = look.row(8)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(parts.main_button(look.say("map.close"), close))
	right.add_child(parts.padded(foot, 20, 10))
	_fill_list()
	_fill_page()


func close() -> void:
	if _over != null:
		_over.queue_free()
		_over = null


## What the maker is doing, as a name that chapters have in `here`.
func here() -> String:
	if window._empty != null:
		return "start"
	if window._picker != null:
		return "picker"
	if window.mode == "walking":
		return "walk"
	return window.desk.layer


func chapter_for(where: String) -> int:
	for i in chapters.size():
		if where in chapters[i].here:
			return i
	return 0


func show_chapter(i: int) -> void:
	at = i
	_fill_list()
	_fill_page()


# The chapters with these words in them. The first one opens, unless the one that is open has them, too.
func _found() -> void:
	var some := _matching()
	if not some.is_empty() and not at in some:
		at = some[0]
		_fill_page()
	_fill_list()
	_go_to_words.call_deferred(_page.get_children())


## Opens at the first chapter with these words. False if there is none.
func look_for(text: String) -> bool:
	if not has(text):
		return false
	open()
	_find.text = text
	_found()
	return true


func has(text: String) -> bool:
	return not _with(text.strip_edges().to_lower()).is_empty()


# Down to where the words stand. `all`: what is on the page now.
func _go_to_words(all: Array) -> void:
	var wanted := _find.text.strip_edges().to_lower() if is_open() else ""
	if wanted == "":
		return
	await window.get_tree().process_frame
	for one in all:
		if not is_open() or not is_instance_valid(one) or one.get_parent() != _page:
			return
		var texts: Array = [one] if one is Label else one.find_children("*", "Label", true, false)
		if texts.any(func(l: Label) -> bool: return l.text.to_lower().contains(wanted)):
			_scroll.scroll_vertical = int(maxf(one.position.y - 40.0, 0.0))
			return


func _matching() -> Array:
	return _with(_find.text.strip_edges().to_lower())


func _with(wanted: String) -> Array:
	return range(chapters.size()).filter(func(i: int) -> bool:
		return wanted == "" or chapters[i].title.to_lower().contains(wanted) or chapters[i].blocks.any(func(b: Array) -> bool: return b[1].to_lower().contains(wanted)))


func _fill_list() -> void:
	parts.clear(_list)
	var some := _matching()
	for i in some:
		var row: Button = parts.button(chapters[i].title, show_chapter.bind(i))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.clip_text = true
		row.add_theme_stylebox_override("normal", look.box(Color(look.ACCENT, 0.16) if i == at else Color.TRANSPARENT, 10, 4))
		_list.add_child(row)
	if some.is_empty():
		_list.add_child(look.paragraph(say("nothing"), 3, 13, look.FAINT))


func _fill_page() -> void:
	parts.clear(_page)
	_page.add_child(look.paragraph(chapters[at].title, 2, 26, look.INK, 660))
	for block in chapters[at].blocks:
		match block[0]:
			"heading":
				_page.add_child(look.gap(4))
				_page.add_child(_text(block[1], 17, look.INK, 640))
			"text":
				_page.add_child(_text(block[1], 15, look.SOFT))
			"row":
				var pair: HBoxContainer = look.row(16)
				var name := _text(block[1].get_slice("|", 0), 14, look.INK, 600)
				name.size_flags_stretch_ratio = 0.45
				pair.add_child(name)
				pair.add_child(_text(block[1].get_slice("|", 1), 14, look.SOFT))
				_page.add_child(pair)
			"\"":
				# What a maker writes or thinks: set off by a line at its side.
				var said := PanelContainer.new()
				var box: StyleBoxFlat = look.box(Color(look.ACCENT, 0.07), 14, 8)
				box.border_width_left = 2
				box.border_color = look.ACCENT
				said.add_theme_stylebox_override("panel", box)
				said.add_child(_text(block[1], 15, look.INK, 500))
				_page.add_child(said)
			_:
				var line: HBoxContainer = look.row(8)
				var sign: Label = look.label(block[0], 15, look.ACCENT, 600)
				sign.custom_minimum_size.x = 20
				sign.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				line.add_child(sign)
				line.add_child(_text(block[1], 15, look.SOFT))
				_page.add_child(line)
	_scroll.set_deferred("scroll_vertical", 0)


# A paragraph of ours may be longer than the 600 letters that a text from a scenario gets.
func _text(text: String, size: int, colour: Color, weight := 450) -> Label:
	var made: Label = look.paragraph("", -1, size, colour, weight)
	made.text = text.strip_edges()
	made.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	return made


# --- Reading it ----------------------------------------------------------------------------------

static func read(text: String) -> Array:
	var out := []
	var going_on := false            # the next line belongs to the paragraph or the entry before
	for raw in text.replace("\r", "").split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with("## "):
			out.append({"title": _plain(line.substr(3)), "here": [], "blocks": []})
			going_on = false
			continue
		if out.is_empty():
			continue
		var blocks: Array = out[-1].blocks
		if line.begins_with("<!-- here:"):
			out[-1].here = Array(line.trim_prefix("<!-- here:").trim_suffix("-->").split(",")).map(func(n: String) -> String: return n.strip_edges())
		elif line == "" or line.begins_with("<!--"):
			going_on = false
		elif line.begins_with("### "):
			blocks.append(["heading", _plain(line.substr(4))])
			going_on = false
		elif line.begins_with("|"):
			var cells := line.trim_prefix("|").trim_suffix("|").split("|")
			if cells.size() >= 2 and not cells[0].strip_edges().begins_with("---") and cells[0].strip_edges() != "":
				blocks.append(["row", _plain(cells[0].strip_edges()) + "|" + _plain(cells[1].strip_edges())])
			going_on = false
		elif line.begins_with("> "):
			blocks.append(["\"", _plain(line.substr(2))])
			going_on = false
		elif line.begins_with("- "):
			blocks.append(["•", _plain(line.substr(2))])
			going_on = true
		elif line.get_slice(". ", 0).is_valid_int() and line.contains(". "):
			blocks.append([line.get_slice(". ", 0) + ".", _plain(line.substr(line.find(". ") + 2))])
			going_on = true
		elif going_on:
			blocks[-1][1] += " " + _plain(line)
		else:
			blocks.append(["text", _plain(line)])
			going_on = true
	return out


# Without the signs for bold and code, and of a link only its words.
static func _plain(text: String) -> String:
	return RegEx.create_from_string("\\[([^\\]]+)\\]\\([^)]*\\)").sub(text.replace("**", "").replace("`", ""), "$1", true)
