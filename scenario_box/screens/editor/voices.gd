extends RefCounted
## The tab "Lines" of the sheet "Sounds and faces": every line that can be recorded, and which recording it has.
## A recording that is called like its line finds it by itself.

var media: Control                 # media.gd, the sheet
var mission: RefCounted:
	get: return media.mission
var parts: RefCounted:
	get: return media.parts
var look: RefCounted:
	get: return media.look
var window: CanvasLayer:
	get: return media.window
var files: RefCounted:
	get: return media.files


func say(key: String, values := {}) -> String:
	return media.say(key, values)


func fill(all: VBoxContainer) -> void:
	all.add_child(media.sheet.talking.row())
	all.add_child(look.paragraph(say("media.about_sounds"), 5, 14, look.SOFT))
	var record: Button = parts.button(say("media.copy_lines"), copy_lines, "", say("media.copy_lines_tip"))
	record.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var asked: Array = lines()
	var with_it: HFlowContainer = look.flow(12)
	with_it.add_child(record)
	if not asked.is_empty():
		var have: int = asked.filter(func(l: Dictionary) -> bool: return l.voice is String).size()
		with_it.add_child(look.label(say("media.recorded", {"have": have, "count": asked.size()}), 14, look.GOOD if have == asked.size() else look.SOFT))
	all.add_child(with_it)


## Everything that somebody can record: [{called, words, who, by, text, voice, part, at}]. `called` is the name that a file needs
## to find its line: bridge_taken_2, briefing_1, ending_won. `words` are its first ones, for `_file_of`.
func lines() -> Array:
	var out := []
	for n in mission.all_of("talks"):
		var talk: Variant = mission.all_of("talks")[n]
		var all: Variant = talk.get("lines") if talk is Dictionary else null
		for i in all.size() if all is Array else 0:
			_line_into(out, all[i], "%s_%d" % [n, i + 1], "say", ["talks", n], i)
	var briefing: Variant = window.desk.edits.scenario.get("briefing")
	var number := 0
	for i in briefing.size() if briefing is Array else 0:
		if briefing[i] is Dictionary and briefing[i].has("say"):
			number += 1
			_line_into(out, briefing[i], "briefing_%d" % number, "say", ["briefing"], i)
	for n in mission.all_of("endings"):
		_line_into(out, mission.all_of("endings")[n], "ending_" + str(n), "text", ["endings", n], -1)
	return out


func _line_into(out: Array, line: Variant, called: String, key_: String, part: Array, at: int) -> void:
	if line is Dictionary and line.get(key_) is String and line[key_] != "" and out.size() < 2000:
		out.append({"called": called, "words": _first_words(mission.read(line[key_]), 47 - called.length()), "who": line.get("who"), "by": line.get("by"), "text": mission.read(line[key_]), "voice": line.get("voice"), "part": part, "at": at})


# "The road is watched." as "the_road_is_watched", for the name of a file.
func _first_words(text: String, room: int) -> String:
	var out := ""
	for word: String in files.media_name(text.left(60).replace("'", "").replace("’", "").replace(".", " ") + ".ogg").trim_prefix("media/").get_basename().split("_", false).slice(0, 4):
		if out.length() + word.length() + 1 > mini(room, 26):
			break
		out += ("_" if out != "" else "") + word
	return out if out != "file" else ""


## The name for a recording of this line, with its first words, so that it still finds the line after others were put in between.
func _file_of(l: Dictionary) -> String:
	return l.called + ("_" + l.words if l.words != "" else "")


## Which of these lines a recording with this name belongs to: the words count first, then the number alone. {} for none.
static func line_for(file: String, all: Array) -> Dictionary:
	for l in all:
		if l.words != "" and file == l.called + "_" + l.words:
			return l
	for l in all:
		var talk: String = l.called.left(l.called.rfind("_") + 1)
		var rest := file.trim_prefix(talk)
		if l.words != "" and talk != "" and rest != file and rest.get_slice("_", 0).is_valid_int() and rest.get_slice("_", 0) + "_" + l.words == rest:
			return l
	for l in all:
		if file == l.called:
			return l
	return {}


## For whoever records it: one line for each recording that is still missing, or for all if none is.
func copy_lines() -> void:
	var all := lines()
	var missing := all.filter(func(l: Dictionary) -> bool: return not l.voice is String)
	if not missing.is_empty():
		all = missing
	if all.is_empty():
		window.desk.tell(say("media.no_lines"))
		return
	var text := [say("media.lines_head")]
	for l in all:
		var who: String = mission.shown("person", l.who) if l.who is String else ""
		text.append("%s.ogg\t%s\t%s" % [_file_of(l), who + (" (%s)" % say("talk." + l.by) if l.by is String and l.by in ["radio", "shout", "thought"] else ""), look.plain(l.text, 600)])
	DisplayServer.clipboard_set("\n".join(text))
	window.desk.tell(say("media.lines_copied", {"count": all.size()}))


## Gives recordings to the lines they are called like. Only to lines without a recording: what the maker has chosen themselves stays.
func came(new: Array) -> int:
	var open := lines().filter(func(l: Dictionary) -> bool: return not l.voice is String)
	var to := []
	for file: String in new:
		var l := line_for(file.get_file().get_basename(), open) if files.reader_script().is_sound(file) else {}
		if not l.is_empty():
			open.erase(l)
			to.append(l.merged({"file": file}))
	if to.is_empty():
		return 0
	mission._as_one(say("do.voices", {"count": to.size()}), func() -> void:
		for l in to:
			var file: String = l.file
			var whole: Variant = window.desk.edits.scenario
			for key_ in l.part:
				whole = whole[key_]
			whole = whole.duplicate(true)
			match l.part[0]:
				"talks": whole.lines[l.at]["voice"] = file
				"briefing": whole[l.at]["voice"] = file
				_: whole["voice"] = file
			window.desk.edits.set_part(l.part, whole))
	return to.size()
