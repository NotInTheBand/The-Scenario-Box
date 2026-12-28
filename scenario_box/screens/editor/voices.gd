extends RefCounted
## The tab "Lines" of the sheet "Sounds and faces": every line that somebody can record, who says it, and whether its clip is there and still
## fits. From here the lines go out, to a voice program such as ElevenLabs or to somebody with a microphone, and what comes back
## finds its line. The Box itself connects to nobody: the maker copies a text, and drops the files here. docs/voices.md has the whole way.

const AT_ONCE := 60                 # rows, because a long campaign mission has hundreds and each click draws them anew

var media: Control                  # media.gd, whose tab this is
var sheet: Control:
	get: return media.sheet
var mission: RefCounted:
	get: return media.sheet.mission
var parts: RefCounted:
	get: return media.sheet.parts
var look: RefCounted:
	get: return media.sheet.look
var window: CanvasLayer:
	get: return media.sheet.window
var files: RefCounted:
	get: return media.sheet.window.files
var clips_in: RefCounted:           # clips_in.gd
	get:
		if clips_in == null:
			clips_in = window.late.call("clips_in").new()
			clips_in.voices = self
		return clips_in

var _lines: GDScript:
	get: return window.late.call("edit/lines.gd")
var _shows := "all"                 # all, or one state of lines.gd
var _who := ""                      # only this person, "" for everybody
var _rows := AT_ONCE
var _out := false                   # the box for voice programs is open
var _kind := "tags"
var texts := []                     # what went out since the editor was opened: [{"who", "lines": {name: what it said}}]
var again := {}                     # name of a line -> its clip, of which the maker wants another take
var _copied := {}                   # which parts of the text were copied: [who, kind, number] -> true


func say(key: String, values := {}) -> String:
	return media.say("lines." + key, values)


# --- The lines -----------------------------------------------------------------------------------

func lines() -> Array:
	var reads: RefCounted = _lines.new()
	reads.setup(mission.read, files.media_name, sheet.talking.of_line)
	var out: Array = reads.lines(sheet.desk.edits.scenario)
	for l in out:
		if again.has(l.called) and again[l.called] == l.voice:
			l["again"] = true
	return out


func noted() -> Dictionary:
	return _lines.noted(sheet.desk.edits.scenario)


## person -> the voice they had, here or in another mission of the pack.
func names_known() -> Dictionary:
	var out := {}
	var others: Variant = files.rest_of_pack().get("scenarios")
	for n in others if others is Dictionary else {}:
		if others[n] is Dictionary:
			out.merge(_lines.noted(others[n]).names, true)
	out.merge(noted().names, true)
	return out


func who_says(l: Dictionary) -> String:
	return look.plain(mission.shown("person", l.who), 40) if l.who is String and l.who != "" else say("nobody")


# --- The page ------------------------------------------------------------------------------------

func fill(all: VBoxContainer) -> void:
	all.add_child(sheet.talking.row())
	var said: Dictionary = noted().said
	var some := lines()
	if some.is_empty():
		all.add_child(parts.nothing_yet(say("none"), [[media.say("new.talks"), window.begin_entry.bind("talks")]]))
		return
	var states := {"missing": 0, "changed": 0, "again": 0, "there": 0, "quiet": 0}
	for l in some:
		l["state"] = _lines.state(l, said)
		states[l.state] += 1
	var speakers := _speakers(some)
	if _who != "" and not speakers.has(_who):
		_who = ""
	if _shows != "all" and states[_shows] == 0:
		_shows = "all"
	all.add_child(look.paragraph(say("about"), 4, 14, look.SOFT))
	var row: HFlowContainer = look.flow(8)
	row.add_child(parts.button(say("program"), func() -> void:
		_out = not _out
		if _out and _who == "":
			_who = next_to_speak()       # one voice speaks a whole text, so mostly it goes out person by person
		media.fill(), "down" if _out else "right", say("program_tip")))
	row.add_child(parts.button(say("table"), copy_table, "", say("table_tip")))
	all.add_child(row)
	if _out:
		_program(all, some, speakers)
	all.add_child(look.gap(4))
	var chips: HFlowContainer = look.flow(6)
	for one in ["all", "missing", "changed", "again", "quiet"]:
		if one == "all" or states[one] > 0:
			chips.add_child(_chip("%s  %d" % [say("show_" + one), some.size() if one == "all" else states[one]], _shows == one, func() -> void: _shows = one))
	if speakers.size() > 1:
		chips.add_child(look.gap(0, 10))
		for who in speakers.keys().slice(0, 12):
			chips.add_child(_chip("%s  %d" % [who_says({"who": who}), speakers[who]], _who == who, func() -> void: _who = "" if _who == who else who))
	all.add_child(chips)
	var shown := some.filter(func(l: Dictionary) -> bool: return (_shows == "all" or l.state == _shows) and (_who == "" or l.who is String and l.who == _who))
	for l in shown.slice(0, _rows):
		_line(all, l, said)
	if shown.is_empty():
		all.add_child(look.paragraph(say("none_here"), 2, 14, look.FAINT))
	if shown.size() > _rows:
		var more: Button = parts.button(say("show_more", {"count": mini(shown.size() - _rows, AT_ONCE)}), func() -> void:
			_rows += AT_ONCE
			media.fill())
		more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		all.add_child(more)


func _speakers(some: Array) -> Dictionary:
	var out := {}
	for l in some:
		if l.who is String and l.who != "":
			out[l.who] = out.get(l.who, 0) + 1
	return out


func _chip(text: String, on: bool, press: Callable) -> Button:
	var made: Button = look.chip(text, on)
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(func() -> void:
		press.call()
		_rows = AT_ONCE
		media.fill())
	return made


func _line(all: VBoxContainer, l: Dictionary, said: Dictionary) -> void:
	var row: HBoxContainer = media.panel(all, false)
	var play: Button = media.play_button(l.voice)
	play.disabled = not l.voice is String
	play.modulate.a = 0.3 if play.disabled else 1.0
	row.add_child(play)
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	words.add_child(look.paragraph(l.text, 3, 15, look.INK, 480))
	var about: String = who_says(l) + " · " + _where(l)
	match l.state:
		"there": words.add_child(look.paragraph(about + " · " + look.plain(l.voice.get_file(), 48), 2, 13, look.SOFT))
		"missing": words.add_child(look.paragraph(about + " · " + say("is_missing" if l.talking != "mixed" else "is_mixed"), 2, 13, look.FAINT))
		"quiet": words.add_child(look.paragraph(about + " · " + say("is_" + l.talking) + (" · " + say("not_played", {"file": look.plain(l.voice.get_file(), 48)}) if l.voice is String else ""), 2, 13, look.FAINT))
		"changed":
			words.add_child(look.paragraph(about + " · " + look.plain(l.voice.get_file(), 48), 2, 13, look.SOFT))
			if _lines.says_else(l, said):
				words.add_child(look.paragraph(say("is_changed", {"text": look.plain(said[l.voice], 160)}), 3, 13, look.WARN))
			if l.was != "":
				words.add_child(look.paragraph(media.say("clips_out.other_person", {"name": who_says({"who": l.was})}), 3, 13, look.WARN))
		"again":
			words.add_child(look.paragraph(about + " · " + look.plain(l.voice.get_file(), 48), 2, 13, look.SOFT))
			words.add_child(look.paragraph(say("is_again"), 2, 13, look.WARN))
	if _lines.has_values(l.text) and l.state != "quiet":
		words.add_child(look.paragraph(say("has_values"), 2, 13, look.WARN))
	if l.state == "changed":
		var fits: Button = parts.button(say("still_fits"), func() -> void: give([[l, l.voice]], {}, say("do_fits")), "", say("still_fits_tip"))
		fits.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(fits)
	if l.state in ["there", "again"]:
		var other: Button = parts.button("", func() -> void:
			if l.state == "again":
				again.erase(l.called)
			else:
				again[l.called] = l.voice
			media.fill(), "redo" if l.state == "there" else "cross", say("another_take" if l.state == "there" else "keep_take"))
		other.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(other)
	var pick: Button
	if l.part[0] == "endings":
		pick = media.voice_button(l.voice, func(now: Variant) -> void: give([[l, now]]))
	else:
		var whole: Variant = mission.entry("talks." + l.part[1]).lines if l.part[0] == "talks" else sheet.desk.edits.scenario.briefing
		pick = sheet.talking.line_button(whole[l.at], func(fields: Dictionary) -> void: _change(l, fields))
	pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pick)


func _change(l: Dictionary, fields: Dictionary) -> void:
	var whole: Variant = sheet.desk.edits.scenario
	for key in l.part:
		whole = whole[key]
	whole = whole.duplicate(true)
	var lines_: Array = whole.lines if l.part[0] == "talks" else whole
	lines_[l.at] = sheet.talking.changed(lines_[l.at], fields)
	sheet.desk.edits.set_part(l.part, whole)


func _where(l: Dictionary) -> String:
	match l.part[0]:
		"talks": return "%s, %d" % [look.plain(mission.title("talks." + l.part[1]), 40), l.at + 1]
		"briefing": return media.say("music.at_briefing")
	return look.plain(mission.title("endings." + l.part[1]), 40)


# --- Out to a voice program ----------------------------------------------------------------------

func _program(all: VBoxContainer, some: Array, speakers: Dictionary) -> void:
	var pane: PanelContainer = look.told()
	var box: VBoxContainer = look.column(9)
	pane.add_child(box)
	all.add_child(pane)
	var who := [["", say("everybody")]]
	for one in speakers:
		var open_ := some.filter(func(l: Dictionary) -> bool: return l.who is String and l.who == one and _lines.waits(l.state)).size()
		who.append([one, "%s  %s" % [who_says({"who": one}), str(open_) if open_ > 0 else "✓"]])
	var pick: OptionButton = parts.chooser(who, _who, func(now: String) -> void:
		_who = now
		media.fill())
	pick.custom_minimum_size.x = 260
	box.add_child(parts.pair(say("whose"), pick))
	if _who != "":
		var voice: LineEdit = parts.field(names_known().get(_who, ""), func(text: String) -> void: note_voice(_who, text), say("voice_empty"), 48)
		voice.size_flags_horizontal = Control.SIZE_FILL
		voice.custom_minimum_size.x = 260
		voice.tooltip_text = say("voice_tip")
		box.add_child(parts.pair(say("voice"), voice))
	box.add_child(look.label(say("model"), 14, look.SOFT))
	box.add_child(parts.choice(["tags", "breaks", "plain"].map(func(k: String) -> Array: return [k, say("model_" + k)]), _kind, func(now: String) -> void:
		_kind = now
		media.fill()))
	var mine := _for_program(some)
	if mine.is_empty():
		box.add_child(look.paragraph(say("all_there"), 2, 14, look.GOOD))
		return
	var out: Array = _lines.for_program(mine, _kind)
	var seconds := 0.0
	var letters := 0
	for l in mine:
		seconds += _lines.seconds_for(l.text)
	for t in out:
		letters += t.text.length()
	box.add_child(look.paragraph(say("how_much", {"count": mine.size(), "letters": letters, "time": look.clock(ceilf(seconds))}), 2, 14, look.INK))
	var row: HFlowContainer = look.flow(6)
	for i in mini(out.size(), 24):
		var key := [_who, _kind, i, out[i].text.hash()]
		var made: Button = parts.main_button(say("copy") if out.size() == 1 else say("copy_part", {"part": i + 1, "all": out.size()}), func() -> void:
			DisplayServer.clipboard_set(out[i].text)
			_copied[key] = true
			var went := {}
			for l in out[i].lines:
				went[l.called] = _lines.as_said(l.text)
			texts = texts.slice(-50) + [{"who": _who, "lines": went}]
			sheet.desk.tell(say("copied", {"count": out[i].lines.size()}))
			media.fill())
		if _copied.has(key):
			parts.stand_out(made, false)
			made.text = "✓  " + made.text
		row.add_child(made)
	box.add_child(row)
	for step in ["step_1" if _who != "" or speakers.size() < 2 else "step_1_all", "step_2", "step_3"]:
		box.add_child(look.paragraph(say(step), 5, 14, look.SOFT))
	box.add_child(look.paragraph(say("terms"), 5, 13, look.FAINT))


## The first person who has two lines or more without a clip, or else one. "" if nobody has.
func next_to_speak() -> String:
	var said: Dictionary = noted().said
	var open_ := _speakers(lines().filter(func(l: Dictionary) -> bool: return _lines.waits(_lines.state(l, said))))
	for least in [2, 1]:
		for who in open_:
			if open_[who] >= least:
				return who
	return ""


# What still needs a clip.
func _for_program(some: Array) -> Array:
	return some.filter(func(l: Dictionary) -> bool: return _lines.waits(l.state) and (_who == "" or l.who is String and l.who == _who))


## For whoever records it: one row for each line that is still without a clip, or for all if none is.
func copy_table() -> void:
	var said: Dictionary = noted().said
	var some := lines().filter(func(l: Dictionary) -> bool: return _who == "" or l.who is String and l.who == _who)
	var missing := some.filter(func(l: Dictionary) -> bool: return _lines.waits(_lines.state(l, said)))
	if not missing.is_empty():
		some = missing
	if some.is_empty():
		sheet.desk.tell(say("none"))
		return
	DisplayServer.clipboard_set(_lines.table(say("table_head").split("|"), some.map(func(l: Dictionary) -> Array:
		return [_lines.file_of(l), who_says(l) if l.who is String else "", media.say("talk." + l.by) if l.by is String and l.by in ["radio", "near", "shout", "thought"] else "", look.plain(l.text, 600)])))
	sheet.desk.tell(say("table_copied", {"count": some.size()}))


# --- And back ------------------------------------------------------------------------------------

## Clips from the maker's PC. True if they are looked after here, false if each is an ordinary file that comes in as it is called.
## Those with a name of ours find their line at once. For all others the maker sees first which goes where.
func takes(paths: Array) -> bool:
	return clips_in.takes(paths)


func is_from_a_program(path: String) -> bool:
	return _lines.from_name(path).at != ""


## Files that came into the pack under names that belong to lines. Gives how many found one that waited.
func came(some: Array) -> int:
	var said: Dictionary = noted().said
	var open_ := lines().filter(func(l: Dictionary) -> bool: return _lines.waits(_lines.state(l, said)))
	var to := []
	for file: String in some:
		var l: Dictionary = _lines.line_for(file.trim_prefix("media/").get_basename(), open_) if files.reader_script().is_sound(file) else {}
		if not l.is_empty():
			open_.erase(l)
			to.append([l, file])
	give(to)
	return to.size()


## Puts clips on lines, as one step for undo: [[line, file or null], ...]. What each line says now is noted, so that a later change shows.
func give(to: Array, names := {}, text := "") -> void:
	if to.is_empty():
		return
	mission._as_one(text if text != "" else media.say("do.voices", {"count": to.size()}), func() -> void:
		var edits: RefCounted = sheet.desk.edits
		var all: Dictionary = noted()
		for one in to:
			var l: Dictionary = one[0]
			var whole: Variant = edits.scenario
			for key in l.part:
				whole = whole[key]
			whole = whole.duplicate(true)
			var line: Dictionary = whole.lines[l.at] if l.part[0] == "talks" else (whole[l.at] if l.part[0] == "briefing" else whole)
			if one[1] == null:
				line.erase("voice")
			else:
				line["voice"] = one[1]
				all.said[one[1]] = _lines.spoken(l.text).left(_lines.MOST_TEXT)
			edits.set_part(l.part, whole)
		_whose(all, to.map(func(one: Array) -> Variant: return one[1]))
		for who in names:
			all.names[who] = names[who]
		_note(all))


## The same where a line is changed elsewhere, as in "Talks": `how` puts the file there, `text` is what the line says.
func chosen(file: Variant, text: Variant, how: Callable) -> void:
	if not file is String:
		how.call()
		return
	mission._as_one(media.say("do.voices", {"count": 1}), func() -> void:
		how.call()
		var all: Dictionary = noted()
		all.said[file] = _lines.spoken(mission.read(text) if text is String else "").left(_lines.MOST_TEXT)
		_whose(all, [file])
		_note(all))


func note_voice(who: String, voice: String) -> void:
	mission._as_one(say("do_voice"), func() -> void:
		var all := noted()
		if voice.strip_edges() == "":
			all.names.erase(who)
		else:
			all.names[who] = voice.strip_edges()
		_note(all))


# Notes who says these files now. If several people share one, it is nobody's in particular.
func _whose(all: Dictionary, files_: Array) -> void:
	var people := {}
	for l in lines():
		if l.voice is String:
			people.get_or_add(l.voice, {})[l.who if l.who is String else ""] = true
	for file in files_:
		if file is String:
			all.who.erase(file)
			if people.get(file, {}).size() == 1 and people[file].keys()[0] != "":
				all.who[file] = people[file].keys()[0]


# Only what still belongs to something stays.
func _note(all: Dictionary) -> void:
	var edits: RefCounted = sheet.desk.edits
	var used := {}
	for l in lines():
		if l.voice is String:
			used[l.voice] = true
	for part in ["said", "who"]:
		for file in all[part].keys():
			if not used.has(file):
				all[part].erase(file)
	for part in all.keys():
		if all[part].is_empty():
			all.erase(part)
	var desk: Dictionary = edits.scenario.desk.duplicate(true) if edits.scenario.get("desk") is Dictionary else {}
	if all.is_empty():
		desk.erase("voices")
	else:
		desk["voices"] = all
	edits.set_part(["desk"], desk if not desk.is_empty() else null)
