extends RefCounted
## How people talk: with recordings, with noises like in an old game, with both, or only in writing. The mission says it, a person
## can say something else, and a line has the last word. This is where a maker chooses it, on the sheets and in the panel at the
## right. What counts for a line is asked in format/reader.gd, so that the editor never shows anything else than what players hear.

const WAYS := ["voices", "noises", "mixed", "text"]
const LOUD := 60.0                # as loud as players have it at first

var sheet: Control
var mission: RefCounted:
	get: return sheet.mission
var parts: RefCounted:
	get: return sheet.parts
var look: RefCounted:
	get: return sheet.look
var window: CanvasLayer:
	get: return sheet.window

var _maker: RefCounted


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


# --- What counts ---------------------------------------------------------------------------------

func person(who: Variant) -> Dictionary:
	var e: Variant = mission.entry("people." + who) if who is String else null
	if e == null and who is String:
		e = mission.shared.get(who)
	return e if e is Dictionary else {}


## voices, noises, mixed or text.
func of_line(line: Dictionary) -> String:
	return window.scripts["format/reader.gd"].talking_of(line, person(line.get("who")), sheet.desk.edits.scenario)


## Whether players would hear this recording.
func is_used(line: Dictionary) -> bool:
	return line.get("voice") is String and of_line(line) in ["voices", "mixed"]


## How long a line lasts in a battle, in seconds, as `line_seconds` in reader.gd has it for the finished mission.
func lasts(line: Dictionary, text: String) -> float:
	var recorded: float = window.files.pack_reader().sound_seconds(line.voice) if is_used(line) and window.files.pack_reader() != null else 0.0
	return recorded + 0.3 if recorded > 0.0 else window.scripts["format/reader.gd"].seconds_for(window.scripts["format/reader.gd"].letters_of(text))


func has_noises(line: Dictionary) -> bool:
	return line.get("who") is String and (of_line(line) == "noises" or of_line(line) == "mixed" and not line.get("voice") is String)


## As the battle has it: people whose noises nobody chose get some that differ from the others'.
func voice_of(who: String) -> Dictionary:
	return _voices({}).get(who, _how().voice_of(person(who), who))


# `without`: for whom the maker's choice doesn't count.
func _voices(without: Dictionary) -> Dictionary:
	var people: Dictionary = mission.shared.merged(mission.all_of("people"), true)
	for who in without:
		if people.get(who) is Dictionary:
			people[who] = people[who].merged({"noise": null, "noise_pitch": null}, true)
	return _how().voices_of(people, mission.shared.keys(), mission.all_of("talks"))


## How many recordings lie at a line that is heard in another way.
func unused() -> int:
	return _lines().filter(func(line: Dictionary) -> bool: return line.get("voice") is String and not is_used(line)).size()


## Somebody else who has nearly the same noises in this mission, or "". Without a choice it is chance, and with six people it
## happens in every second mission.
func sounds_like(who: String) -> String:
	var all := _voices({})
	if not all.has(who):
		return ""
	for line in _lines():
		if has_noises(line) and line.who != who and all.has(line.who):
			if all[line.who].kind == all[who].kind and absi(all[line.who].pitch - all[who].pitch) < _how().ALIKE:
				return line.who
	return ""


func _lines() -> Array:
	var out := []
	for talk in mission.all_of("talks").values():
		if talk is Dictionary and talk.get("lines") is Array:
			out.append_array(talk.lines)
	out.append_array(mission.briefing())
	return out.filter(func(line: Variant) -> bool: return line is Dictionary)


# --- Hearing it ----------------------------------------------------------------------------------

# Works out who sounds how and when each letter appears. `_noises` is what makes something to hear of it.
func _how() -> GDScript:
	return window.late.call("screens/noises.gd")


func _noises() -> RefCounted:
	if _maker == null:
		_maker = window.heard.noises()
	return _maker


## Plays the noises of a line that stays for so many seconds, of which `from` are over. Gives when each letter of it appears.
func play(line: Dictionary, text: String, seconds := INF, from := 0.0) -> PackedFloat32Array:
	var by: String = line.by if line.get("by") is String else "radio"
	window.sound.volumes.noises = LOUD
	window.sound.say_noises(_noises().line(text, voice_of(line.who), seconds, by), by, false, from)
	return _how().times(text, seconds)


## Somebody says the first thing they have to say in this mission, or a few words of ours.
func hear(who: String) -> void:
	var text := say("talking.sample")
	for line in _lines():
		if line.get("who") is String and line.who == who and line.get("say") is String and line.say.strip_edges() != "":
			text = mission.read(line.say)
			break
	play({"who": who, "by": "near"}, text.left(90))


# --- For the whole mission -----------------------------------------------------------------------

## The choice for the mission, for the top of a sheet.
func row() -> Control:
	var all: VBoxContainer = look.column(6)
	var now: String = window.scripts["format/reader.gd"].talking_of(sheet.desk.edits.scenario)
	all.add_child(look.heading(say("talking")))
	all.add_child(parts.choice(WAYS.map(func(way: String) -> Array: return [way, say("talking." + way)]), now, func(to: String) -> void:
		if to != now:
			sheet.desk.edits.set_part(["talking"], to if to != "voices" else null)))
	all.add_child(look.paragraph(say("talking.about." + now), 4, 14, look.SOFT))
	var left := unused()
	if left > 0:
		all.add_child(look.paragraph(say("talking.unused", {"count": left}), 3, 14, look.WARN))
	all.add_child(look.gap(8))
	return all


# --- For a person --------------------------------------------------------------------------------

## The rows in the panel of a person. The noises only stand there for somebody who has some.
func for_person(panel: Object, who: String) -> void:
	var e := person(who)
	var own: Variant = e.get("talking")
	var as_all := say("talking.as_mission", {"how": say("talking." + of_line({}))})
	var ways := WAYS.map(func(way: String) -> Array: return [way, say("talking." + way), ""])
	panel._choose(say("talking.person"), say("talking." + own) if own in WAYS else as_all, not own in WAYS, [[null, as_all, ""]] + ways,
		func(to: Variant) -> void: panel._change({"talking": to}))
	if not of_line({"who": who}) in ["noises", "mixed"] and not e.has("noise") and not e.has("noise_pitch") and not _lines().any(func(line: Dictionary) -> bool: return line.get("who") is String and line.who == who and has_noises(line)):
		return
	var by_itself: Dictionary = _voices({who: true}).get(who, _how().voice_of({}, who))
	var now := voice_of(who)
	var usual := say("talking.by_itself", {"how": mission.shown("noise", by_itself.kind)})
	var chosen: bool = e.get("noise") is String and e.noise == now.kind
	panel._choose(say("talking.noise"), mission.shown("noise", now.kind) if chosen else usual, not chosen, [[null, usual, ""]] + mission.options("noise"),
		func(to: Variant) -> void: _change_and_hear(panel, who, {"noise": to}))
	var high: Control = parts.number(now.pitch, 50, 200, 5, func(to: float) -> void: _change_and_hear(panel, who, {"noise_pitch": int(to) if int(to) != by_itself.pitch else null}))
	panel._all.add_child(parts.pair(say("talking.pitch"), high, "%"))
	var listen: Button = parts.button(say("talking.hear"), hear.bind(who), "play")
	listen.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel._all.add_child(listen)
	var like := sounds_like(who)
	if like != "":
		panel._all.add_child(look.paragraph(say("talking.like", {"who": mission.shown("person", like)}), 2, 13, look.WARN))


func _change_and_hear(panel: Object, who: String, fields: Dictionary) -> void:
	panel._change(fields)
	hear(who)


# --- For a line ----------------------------------------------------------------------------------

## The loudspeaker beside a line: what is heard with it, and the list to change that. `done` gets the line's new fields, null for
## one that goes.
func line_button(line: Dictionary, done: Callable) -> Button:
	var how := of_line(line)
	var file: Variant = line.get("voice")
	var tip := say("talk.no_voice")
	var sign := "sound"
	var colour: Color = look.FAINT
	if is_used(line):
		tip = say("talk.voice", {"file": look.plain(file.get_file(), 48)})
		colour = look.ACCENT
	elif has_noises(line):
		sign = "noise"
		tip = say("talking.line_noises", {"how": mission.shown("noise", voice_of(line.who).kind)})
		colour = look.ACCENT if line.has("talking") else look.SOFT
	elif how == "text":
		tip = say("talking.line_text")
		sign = "silent"
	if file is String and not is_used(line):
		tip += "\n" + say("talking.line_unused", {"file": look.plain(file.get_file(), 48)})
		colour = look.WARN
	var made: Button = parts.button("", Callable(), sign, tip)
	made.get_meta("sign").colour = colour
	made.pressed.connect(func() -> void: _choose_for(made.get_global_rect(), line, done))
	return made


func _choose_for(near: Rect2, line: Dictionary, done: Callable) -> void:
	var without := line.duplicate()
	without.erase("talking")
	var usual := of_line(without)
	var rows := []
	if line.has("talking"):
		rows.append(["", say("talking.as_others", {"how": say("talking." + usual)}), ""])
	for way in ["noises", "text"]:
		if line.get("talking") != way and (line.has("talking") or usual != way) and (way != "noises" or line.get("who") is String):
			rows.append([way, say("talking.this_" + way), ""])
	if has_noises(line):
		rows.push_front([">", say("talking.hear"), ""])
	sheet.media.choose(near, "sound", line.get("voice"), func(file: Variant) -> void:
		var fields := {"voice": file}
		# Whoever picks a recording wants to hear it, whatever the mission or the person says.
		if file is String:
			fields["talking"] = null if usual in ["voices", "mixed"] else "voices"
		elif line.get("talking") == "voices":
			fields["talking"] = null
		sheet.media.tab("voices").chosen(file, line.get("say"), func() -> void: done.call(fields)), true, true, false, rows, func(way: String) -> void:
			if way == ">":
				play(line, mission.read(str(line.get("say", ""))))
			else:
				done.call({"talking": way if way != "" else null}))


## A line with these fields changed, for `done` above.
static func changed(line: Dictionary, fields: Dictionary) -> Dictionary:
	var out := line.duplicate(true)
	for key in fields:
		if fields[key] == null:
			out.erase(key)
		else:
			out[key] = fields[key]
	return out
