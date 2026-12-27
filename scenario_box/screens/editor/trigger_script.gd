extends Control
## A trigger as script: a small part of Lua's way of writing. `format/script.gd` writes it and reads it back. It is only
## another way to write the same trigger, and nothing of it is ever run.
##
## Text without a mistake becomes a change of the mission a moment after the last key. With a mistake, the mission keeps
## what it had, and the text stays here until it is right or thrown away. If somebody else changed the same trigger meanwhile,
## neither of the two is lost without a word: the maker says which one counts.

const WAIT := 0.7
const CODE := {
	"word": Color(0.93, 0.77, 0.5), "text": Color(0.62, 0.82, 0.62), "number": Color(0.82, 0.72, 0.98),
	"note": Color(0.55, 0.6, 0.65), "call": Color(0.6, 0.78, 1.0), "plain": Color(0.92, 0.94, 0.95),
}
const LUA := ["and", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not", "or", "return", "then", "true", "while"]

var sheet: Control
var whole := false                 # every trigger in one text
var _code: CodeEdit
var _note: PanelContainer
var _note_row: HBoxContainer
var _why: Label
var _open := "-"                   # what the text shows: an id, or "" for all
var _base := ""                    # the text as the Box wrote it, or as it was last taken over
var _late := -1.0
var _lines := {}
var _found := []
var _had := []                     # what was in the text when the Box wrote it
var _was := {}                     # id -> entry, as the mission had it when the text was written
var _clash := false                # somebody else changed what this text changes, too
var _drafts := {}                  # id -> {"text", "base", "had", "was"}: with mistakes, kept while the maker looks at something else
var _filling := false
var _taking := false               # the text is becoming a change of the mission right now


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	var all: VBoxContainer = sheet.look.column(0)
	all.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(all)
	_note = PanelContainer.new()
	_note.add_theme_stylebox_override("panel", sheet.look.box(Color(0.2, 0.155, 0.09), 14, 7))
	_note_row = sheet.look.row(10)
	_note.add_child(_note_row)
	all.add_child(_note)
	_code = CodeEdit.new()
	_code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_code.gutters_draw_line_numbers = true
	_code.highlight_current_line = true
	_code.indent_automatic = true
	_code.indent_size = 2
	_code.indent_use_spaces = true
	_code.auto_brace_completion_enabled = true
	_code.code_completion_enabled = true
	_code.context_menu_enabled = false
	_code.draw_tabs = false
	_code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_code.scroll_smooth = false
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["JetBrains Mono", "Cascadia Mono", "Consolas", "Menlo", "DejaVu Sans Mono", "monospace"])
	font.allow_system_fallback = true
	_code.add_theme_font_override("font", font)
	_code.add_theme_font_size_override("font_size", 15)
	_code.add_theme_constant_override("line_spacing", 7)
	_code.add_theme_color_override("background_color", sheet.BACK)
	_code.add_theme_color_override("font_color", CODE.plain)
	_code.add_theme_color_override("current_line_color", Color(1, 1, 1, 0.035))
	_code.add_theme_color_override("line_number_color", sheet.look.FAINT)
	_code.add_theme_color_override("caret_color", sheet.look.ACCENT)
	_code.add_theme_color_override("selection_color", Color(sheet.look.ACCENT, 0.25))
	for state in ["normal", "focus", "read_only"]:
		_code.add_theme_stylebox_override(state, sheet.look.box(sheet.BACK, 12, 12))
	_code.syntax_highlighter = _colours()
	_code.text_changed.connect(_typed)
	_code.caret_changed.connect(_moved_to)
	_code.code_completion_requested.connect(_offer)
	_code.text_changed.connect(func() -> void:
		if not _filling and _code.get_word_under_caret().length() > 1:
			_code.request_code_completion())
	all.add_child(_code)
	var foot: PanelContainer = sheet.parts.sheet("top")
	_why = sheet.look.paragraph(say("script.what"), 2, 13, sheet.look.FAINT)
	foot.add_child(sheet.parts.padded(_why, 14, 7))
	all.add_child(foot)


func _colours() -> CodeHighlighter:
	var made := CodeHighlighter.new()
	made.number_color = CODE.number
	made.symbol_color = CODE.plain
	made.function_color = CODE.call
	made.member_variable_color = CODE.plain
	for word in LUA:
		made.add_keyword_color(word, CODE.word)
	made.add_color_region("\"", "\"", CODE.text)
	made.add_color_region("--", "", CODE.note, true)
	return made


func tools() -> Array:
	var out: Array = [sheet.parts.button(say("menu.copy"), func() -> void:
		DisplayServer.clipboard_set(_code.text)
		sheet.window.toast(say("help.copied")), "", say("script.copy_tip"))]
	if sheet.id != "" and not sheet.window._is_narrow:       # the arrow at the left leads there as well
		out.append(sheet.parts.button(say("script.whole"), func() -> void: sheet.desk.choose([])))
	return out


func hint() -> String:
	return say("hint.script")


# --- Text from the mission -----------------------------------------------------------------------

func fill() -> void:
	if _open != sheet.id:
		_leave()
		_open = sheet.id
		if _drafts.has(_open):
			_show_draft(_drafts[_open])
		else:
			_show_text(_written())
		return
	# The mission changed under the text. What the maker is still typing stays.
	if _code.text == _base:
		var now := _written()
		if now != _code.text:
			var line := _code.get_caret_line()
			var column := _code.get_caret_column()
			var down := _code.scroll_vertical
			_show_text(now)
			_filling = true
			_code.set_caret_line(mini(line, _code.get_line_count() - 1))
			_code.set_caret_column(column)
			_code.scroll_vertical = down
			_filling = false
		else:
			_was = _entries()


func left() -> void:
	_leave()
	_open = "-"


## Another mission is open now. Nothing that was written here belongs to it.
func forget() -> void:
	_open = "-"
	_late = -1.0
	_drafts = {}
	_filling = true
	_code.text = ""
	_filling = false
	_base = ""
	_tell_helper()


## The texts that aren't in the mission, because they have a mistake or somebody else changed the same: id -> draft.
func unfinished() -> Dictionary:
	var out := _drafts.duplicate()
	if _open != "-" and _code.text != _base:
		out[_open] = {"text": _code.text, "base": _base, "had": _had, "was": _was}
	return out


## From a safety copy. Gives the ids of those that can be gone on with.
func take_unfinished(all: Dictionary) -> Array:
	for id in all:
		var one: Variant = all[id]
		if one is Dictionary and one.get("text") is String and one.get("base") is String and one.get("had") is Array and one.get("was") is Dictionary \
				and one.had.all(func(n: Variant) -> bool: return n is String) and _still_there(str(id)):
			_drafts[str(id)] = {"text": one.text, "base": one.base, "had": one.had, "was": one.was}
	if _drafts.has(_open):
		_show_draft(_drafts[_open])
	_tell_helper()
	return _drafts.keys()


## A trigger or own step goes by another name, perhaps only because that was undone. A text that isn't finished goes with it.
func renamed(part: String, from: String, to: String) -> void:
	if not part in ["events", "own_steps"]:
		return
	var old := "%s.%s" % [part, from]
	var now := "%s.%s" % [part, to]
	for id in _drafts.keys():
		if id == old or old in _drafts[id].had:
			var draft: Dictionary = _drafts[id]
			_drafts.erase(id)
			_drafts[now if id == old else id] = {"text": _with_name(draft.text, part, from, to), "base": _with_name(draft.base, part, from, to),
				"had": draft.had.map(func(one: String) -> String: return now if one == old else one), "was": _moved(draft.was, old, now)}
	if not _taking and _open != "-" and _code.text != _base and (_open == old or old in _had):
		var line := _code.get_caret_line()
		var column := _code.get_caret_column()
		_filling = true
		_code.text = _with_name(_code.text, part, from, to)
		_code.set_caret_line(mini(line, _code.get_line_count() - 1))
		_code.set_caret_column(column)
		_filling = false
		_base = _with_name(_base, part, from, to)
		_had = _had.map(func(one: String) -> String: return now if one == old else one)
		_was = _moved(_was, old, now)
		if _open == old:
			_open = now
	_tell_helper()


# Where the text defines it and where it names it like that. Otherwise the old name in the text would count as a new one.
static func _with_name(text: String, part: String, from: String, to: String) -> String:
	var where := "(event(?:_json)?\\(\\s*\")%s(?=\")" % from if part == "events" else "((?:own_step_json\\(\\s*\"|(?<![\\w.\"])))%s(?=\"|\\s*\\()" % from
	return RegEx.create_from_string(where).sub(text, "${1}" + to, true)


static func _moved(all: Dictionary, old: String, now: String) -> Dictionary:
	var out := {}
	for id in all:
		out[now if id == old else id] = all[id]
	return out


## What was typed a moment ago counts now, as when the maker saves.
func settle() -> void:
	if _late > 0.0:
		_take_over()


# Whatever was typed counts on leaving, or is kept as a draft if it has a mistake.
func _leave() -> void:
	var id := _open
	if id != "-" and _code.text != _base and _still_there(id) and not _take_over():
		_drafts[id] = {"text": _code.text, "base": _base, "had": _had, "was": _was}
	else:
		_drafts.erase(id)
	_open = "-"
	_late = -1.0
	_tell_helper()


func _still_there(id: String) -> bool:
	return id == "" or sheet.mission.entry(id) != null


# What the text shows, as the mission has it now.
func _entries() -> Dictionary:
	var out := {}
	for id in _had:
		out[id] = _entry(id)
	return out


# An own step may leave out that it has no blanks. The script always says it.
func _entry(id: String) -> Variant:
	var e: Variant = sheet.mission.entry(id)
	return e.merged({"blanks": {}}) if e is Dictionary and sheet.mission.part_of(id) == "own_steps" else e


func _written() -> String:
	var mission: RefCounted = sheet.mission
	var script: RefCounted = sheet.window.script_now()
	var parts := {"values": mission.all_of("values"), "own_steps": mission.all_of("own_steps"), "events": mission.all_of("events")}
	if _open != "":
		parts = {mission.part_of(_open): {mission.name_of(_open): mission.entry(_open)}}
	if parts.has("own_steps"):
		parts.own_steps = parts.own_steps.duplicate()
		for n in parts.own_steps:
			if parts.own_steps[n] is Dictionary and not parts.own_steps[n].has("blanks"):
				parts.own_steps[n] = parts.own_steps[n].merged({"blanks": {}})
	return script.write(parts)


func _show_text(text: String) -> void:
	_put_text(text)
	_base = text
	# What can't be written as text isn't in it from the start, so it isn't missing later.
	_had = _names_in(sheet.window.script_text.read(_base))
	_was = _entries()
	_read()
	_show_state()


func _show_draft(draft: Dictionary) -> void:
	_put_text(draft.text)
	_base = draft.base
	_had = draft.had
	_was = draft.was
	_read()
	_show_state()


func _put_text(text: String) -> void:
	_filling = true
	_code.text = text
	_code.clear_undo_history()
	_filling = false
	_clash = false


static func _names_in(got: Dictionary) -> Array:
	var out := []
	for part in ["values", "own_steps", "events"]:
		for n in got[part]:
			out.append("%s.%s" % [part, n])
	return out


# --- The mission from the text -------------------------------------------------------------------

func _typed() -> void:
	if not _filling:
		_late = WAIT
		_clash = false
		_tell_helper()


func _process(seconds: float) -> void:
	if _late > 0.0 and visible:
		_late -= seconds
		if _late <= 0.0:
			_take_over()


func _read() -> Dictionary:
	var got: Dictionary = sheet.window.script_now().read(_code.text)
	_found = got.found
	_lines = got.lines
	return got


## One change of the mission from everything that is different. False: there is a mistake, and nothing was changed.
## `mine_counts`: the maker has said that this text counts, whatever the mission has by now.
func _take_over(mine_counts := false) -> bool:
	_late = -1.0
	_clash = false
	if _code.text == _base:
		_tell_helper()
		_read()
		_show_state()
		return true
	var got := _read()
	var mission: RefCounted = sheet.mission
	var mine := {}
	for part in ["values", "own_steps", "events"]:
		for n in got[part]:
			mine["%s.%s" % [part, n]] = got[part][n]
	# Another name for the only one in the text renames it everywhere.
	var renamed: String = mine.keys()[0] if _open != "" and mine.size() == 1 and not mine.has(_open) and mission.part_of(mine.keys()[0]) == mission.part_of(_open) else ""
	if _found.is_empty():
		if _open != "" and mine.is_empty():
			_complain(1, say("script.empty"))
		elif renamed != "" and mission.entry(renamed) != null:
			_complain(int(_lines.get(renamed, 1)), say("script.name_taken", {"name": mission.name_of(renamed)}))
		for id in mine:
			if mission.entry(id) == null and not id in _had and not sheet.desk.edits._is_name(mission.name_of(id)):
				_complain(int(_lines.get(id, 1)), say("script.no_name", {"name": mission.name_of(id)}))
	if not _found.is_empty():
		_show_state()
		return false
	# What the maker left alone keeps what somebody else made of it since. What both changed is asked about.
	var todo := []
	for id in mine:
		var from: String = _open if id == renamed else id
		if _was.has(from) and _same(mine[id], _was[from]) or from == id and _same(mine[id], _entry(id)):
			continue
		todo.append(id)
		_clash = _clash or not mine_counts and not _same(_entry(from), _was.get(from))
	var gone: Array = _had.filter(func(id: String) -> bool: return _open == "" and not mine.has(id) and mission.entry(id) != null)
	for id in gone:
		_clash = _clash or not mine_counts and not _same(_entry(id), _was.get(id))
	if _clash:
		_show_state()
		return false
	_base = _code.text
	var open := [_open]
	_taking = true
	mission._as_one(say("do.script"), func() -> void:
		if renamed != "":
			open[0] = sheet.desk.edits.rename(_open, mission.name_of(renamed))
		for id in todo:
			if mission.entry(id) == null:
				if not sheet.desk.edits.scenario.get(mission.part_of(id)) is Dictionary:
					sheet.desk.edits.set_part([mission.part_of(id)], {})
				sheet.desk.edits.set_part([mission.part_of(id), mission.name_of(id)], mine[id])
			else:
				mission.put(id, mine[id])
		if not gone.is_empty():
			mission.remove(gone)
		if _open == "":                            # the text of the whole mission also says what comes first
			for part in ["values", "own_steps", "events"]:
				sheet.desk.edits.sort_part(part, got[part].keys()))
	_taking = false
	_had = mine.keys()
	_was = _entries()
	_drafts.erase(_open)
	if open[0] != _open:
		var still: bool = sheet.id == _open
		_open = open[0]
		if still:
			sheet.desk.choose([_open])
	_tell_helper()
	_show_state()
	return true


func _complain(line: int, text: String) -> void:
	_found.append({"line": line, "text": text, "fix": "", "at": -1, "to": -1})


# Claude keeps its hands off a trigger whose text the maker hasn't finished.
func _tell_helper() -> void:
	var open := {}
	for id in _drafts.keys() + ([_open] if _open != "-" and _code.text != _base else []):
		for one in [id] if id != "" else (_had if id == _open else _drafts[id].had):
			open[one] = true
	sheet.window.hands_off(open)


static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):      # 3 in a file is 3.0 afterwards
		return a == b or is_equal_approx(a, b)
	if a is Dictionary and b is Dictionary:
		return a.size() == b.size() and a.keys().all(func(k: Variant) -> bool: return b.has(k) and _same(a[k], b[k]))
	if a is Array and b is Array:
		return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return _same(a[i], b[i]))
	return typeof(a) == typeof(b) and a == b


## Throws the text away and shows what the mission has.
func throw_away() -> void:
	_drafts.erase(_open)
	_late = -1.0
	_show_text(_written())
	_tell_helper()


# --- What is wrong -------------------------------------------------------------------------------

func _show_state() -> void:
	for i in _code.get_line_count():
		_code.set_line_background_color(i, Color.TRANSPARENT)
	sheet.parts.clear(_note_row)
	if _clash:
		_note.visible = true
		_note_row.add_child(sheet.look.paragraph(say("script.clash"), 3, 14, sheet.look.WARN))
		_note_row.add_child(sheet.parts.button(say("script.mine"), _take_over.bind(true)))
		_note_row.add_child(sheet.parts.button(say("script.throw"), throw_away))
		return
	var worst: Array = _found.duplicate()
	if worst.is_empty():
		# The text is fine, but the mission has a mistake in one of its lines.
		for f in sheet.window.found:
			var line := line_of(str(f.get("id", "")), str(f.get("spot", "")))
			if line > 0 and f.level != "note":
				worst.append({"line": line, "text": f.text, "fix": "", "soft": true, "at": -1, "to": -1})
	_note.visible = not worst.is_empty()
	if worst.is_empty():
		return
	for f in worst.slice(0, 60):
		if f.line >= 1 and f.line <= _code.get_line_count():
			_code.set_line_background_color(f.line - 1, Color(0.75, 0.2, 0.16, 0.24) if not f.has("soft") else Color(0.9, 0.55, 0.2, 0.14))
	var first: Dictionary = worst[0]
	var soft: bool = first.has("soft")
	var said: Label = sheet.look.paragraph(say("script.line", {"line": first.line, "text": first.text}) + ("  " + first.fix if first.get("fix", "") != "" else "") + ("  " + say("script.kept") if not soft else ""), 3, 14, sheet.look.WARN)
	_note_row.add_child(said)
	_note_row.add_child(sheet.parts.button(say("script.show"), func() -> void:
		_code.set_caret_line(first.line - 1)
		_code.center_viewport_to_caret()
		_code.grab_focus()))
	if not soft:
		_note_row.add_child(sheet.parts.button(say("script.throw"), throw_away))


## The line of a spot, or of the nearest one around it. 0: it isn't in this text.
func line_of(id: String, spot: String) -> int:
	if id == "" or not (_open == "" or _open == id):
		return 0
	while true:
		var at := id + ("." + spot if spot != "" else "")
		if _lines.has(at):
			return int(_lines[at])
		if spot == "":
			return 0
		spot = sheet.mission.parent_of(spot)
	return 0


func show_problems() -> void:
	if _late < 0.0:
		_show_state()


# --- The line with the cursor --------------------------------------------------------------------

func _moved_to() -> void:
	if _filling or _open == "" or _late > 0.0:
		return
	var line := _code.get_caret_line() + 1
	var best := ""
	var near := 0
	for at in _lines:
		if at.begins_with(_open + ".") and int(_lines[at]) <= line and int(_lines[at]) >= near and (at.contains(".do.") or at.ends_with(".when")):
			best = at.substr(_open.length() + 1)
			near = int(_lines[at])
	best = sheet.window._step_of(best)
	if best != "" and sheet.desk.spots != [best]:
		sheet.desk.spots = [best]
		sheet.window._details.fill.call_deferred()


func _offer() -> void:
	var before := _code.get_line(_code.get_caret_line()).left(_code.get_caret_column())
	var mission: RefCounted = sheet.mission
	if before.count("\"") % 2 == 1:
		for row in mission.PARTS:
			for id in mission.ids(row):
				var name: String = mission.name_of(id)
				_code.add_code_completion_option(CodeEdit.KIND_MEMBER, name, name, sheet.look.SOFT)
		for word in mission.words.get("orders", {}):
			_code.add_code_completion_option(CodeEdit.KIND_CONSTANT, word, word, CODE.text)
	else:
		for part in ["steps", "conditions"]:
			for one in sheet.tell.menu(part):
				var word: String = {"end": "end_battle", "event": "switch_event"}.get(one.word, one.word)
				if not one.word in ["all", "any", "not", "if", "repeat", "while", "each", "let", "return", "break", "aside", "is", "value"]:
					_code.add_code_completion_option(CodeEdit.KIND_FUNCTION, word, word + "(", CODE.call)
		for n in mission.all_of("own_steps"):
			_code.add_code_completion_option(CodeEdit.KIND_FUNCTION, str(n), str(n) + "(", CODE.call)
		for n in mission.all_of("values"):
			_code.add_code_completion_option(CodeEdit.KIND_VARIABLE, str(n), str(n), CODE.plain)
	_code.update_code_completion_options(false)


# --- For the sheet -------------------------------------------------------------------------------

func key(event: InputEventKey) -> bool:
	# All keys belong to the text, except those that work everywhere. They were looked at before.
	if event.keycode == KEY_ESCAPE and _code.has_focus():
		if _code.get_code_completion_selected_index() >= 0:
			_code.cancel_code_completion()
		else:
			_code.release_focus()
		return true
	return false


func spots() -> Array:
	return []


func rect_of(_spot: String) -> Rect2:
	return get_global_rect()


func end_rect() -> Rect2:
	return get_global_rect()


func show_spot(spot: String) -> void:
	var line := line_of(_open, spot)
	if line > 0:
		_code.set_caret_line(line - 1)
		_code.center_viewport_to_caret()
