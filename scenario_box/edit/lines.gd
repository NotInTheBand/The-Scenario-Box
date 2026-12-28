extends RefCounted
## Everything in a mission that somebody can record, and which clip belongs to which line. It knows no window, no game and no
## sound file: it is handed names, lengths and texts. docs/voices.md goes through it as a maker does.
##
## Programs that make voices don't keep our names. ElevenLabs, for example, calls a clip after the hour and the voice. So besides
## names there are two more ways home: the order in which the clips were made, and how long each line should take to say.

const MOST := 2000
const MOST_TEXT := 600
const LETTERS_A_SECOND := 15.0      # how fast people and programs speak, on average. The clips at hand correct it
const BEFORE_A_WORD := 0.25         # what even the shortest line takes on top
const SKIP_LINE := 0.9              # what it costs to leave a line without a clip, beside being this wrong about a length
const SKIP_CLIP := 0.7
const MOST_PAIRS := 500

## How a text has to look for a voice program. `between` stands between two lines, so that the pause there is longer than any other.
## The newest models read directions in brackets, the older ones only a break, and too many breaks in one text upset them.
const FOR := {
	"tags": {"between": "[long pause]", "shout": "[shouting]", "thought": "[thoughtful]", "letters": 5000, "lines": 60},
	"breaks": {"between": "<break time=\"2.0s\" />", "letters": 5000, "lines": 15},
	"plain": {"between": "", "letters": 5000, "lines": 60},
}

var _read: Callable                 # (text) -> what stands there in the maker's language, because a text can be a key
var _plain: Callable                # (path) -> the name of a file in the pack

var _heard: Callable                # (line) -> how it is heard: voices, noises, mixed or text (reader.gd, `talking_of`)


func setup(read: Callable, plain: Callable, heard := Callable()) -> void:
	_read = read
	_plain = plain
	_heard = heard


# --- The lines -----------------------------------------------------------------------------------

## [{called, words, who, by, text, voice, was, talking, part, at}] in the order of the mission. `called` is the name that a file needs to
## find its line: bridge_taken_2, briefing_1, ending_won. `words` are its first ones, for `file_of`. `was` is the person whose clip it
## has, if somebody else says the line now, or else "".
func lines(s: Dictionary) -> Array:
	var out := []
	var talks: Variant = s.get("talks")
	for n in talks if talks is Dictionary else {}:
		var talk: Variant = talks[n]
		var all: Variant = talk.get("lines") if talk is Dictionary else null
		for i in all.size() if all is Array else 0:
			_into(out, all[i], "%s_%d" % [n, i + 1], "say", ["talks", n], i)
	var briefing: Variant = s.get("briefing")
	var number := 0
	for i in briefing.size() if briefing is Array else 0:
		if briefing[i] is Dictionary and briefing[i].has("say"):
			number += 1
			_into(out, briefing[i], "briefing_%d" % number, "say", ["briefing"], i)
	var endings: Variant = s.get("endings")
	for n in endings if endings is Dictionary else {}:
		_into(out, endings[n], "ending_" + str(n), "text", ["endings", n], -1)
	var whose: Dictionary = noted(s).who
	for l in out:
		l["was"] = whose.get(l.voice, "") if l.voice is String and l.who is String else ""
		if l["was"] == l.who:
			l["was"] = ""
	return out


func _into(out: Array, line: Variant, called: String, field: String, part: Array, at: int) -> void:
	if line is Dictionary and line.get(field) is String and line[field] != "" and out.size() < MOST:
		var text: String = _read.call(line[field])
		out.append({"called": called, "words": _first_words(text, 47 - called.length()), "who": line.get("who"), "by": line.get("by"), "text": text,
			"voice": line.get("voice"), "talking": _heard.call(line) if _heard.is_valid() and part[0] != "endings" else "voices", "part": part, "at": at})


# "The road is watched." as "the_road_is_watched", for the name of a file.
func _first_words(text: String, room: int) -> String:
	var out := ""
	for word: String in _plain.call(text.left(60).replace("'", "").replace("’", "").replace(".", " ") + ".ogg").trim_prefix("media/").get_basename().split("_", false).slice(0, 4):
		if out.length() + word.length() + 1 > mini(room, 26):
			break
		out += ("_" if out != "" else "") + word
	return out if out != "file" else ""


## The name for a clip of this line, with its first words, so that it still finds the line after others were put in between.
static func file_of(l: Dictionary) -> String:
	return l.called + ("_" + l.words if l.words != "" else "")


## Which of these lines a clip with this name belongs to: the words count first, then the number alone. {} for none.
static func line_for(file: String, all: Array) -> Dictionary:
	# A second file of one name is called "name (1)" by the browser and "name_2" in a pack.
	var end := file.get_slice("_", file.get_slice_count("_") - 1)
	for name in [file, file.trim_suffix("_" + end)] if end.is_valid_int() else [file]:
		for l in all:
			if l.words != "" and name == l.called + "_" + l.words:
				return l
		for l in all:
			var talk: String = l.called.left(l.called.rfind("_") + 1)
			var rest: String = name.trim_prefix(talk)
			if l.words != "" and talk != "" and rest != name and rest.get_slice("_", 0).is_valid_int() and rest.get_slice("_", 0) + "_" + l.words == rest:
				return l
	for l in all:
		if file == l.called:
			return l
	return {}


# --- Was the line changed after it was recorded? -------------------------------------------------

## What the maker's window notes about clips and voices: {"said": {file: text}, "who": {file: person}, "names": {person: name
## of the voice}}. It lies in `desk` in the scenario, which nothing reads in a battle.
static func noted(s: Dictionary) -> Dictionary:
	var desk: Variant = s.get("desk")
	var voices: Variant = desk.get("voices") if desk is Dictionary else null
	var out := {"said": {}, "who": {}, "names": {}}
	for part in out:
		if voices is Dictionary and voices.get(part) is Dictionary:
			for key in voices[part]:
				if voices[part][key] is String:
					out[part][str(key)] = voices[part][key]
	return out


## "missing", "changed" (the clip says something else than the line does now, or somebody else says it), "again" (the maker wants another take, as `again` in the
## line says), "there", or "quiet": it is heard as noises or only read, so it needs no clip.
static func state(l: Dictionary, said: Dictionary) -> String:
	if l.get("talking", "") in ["noises", "text"]:
		return "quiet"
	if not l.voice is String or l.voice == "":
		return "missing"
	if says_else(l, said) or l.get("was", "") != "":
		return "changed"
	return "again" if l.get("again", false) else "there"


## Does the clip say something else than the line does now?
static func says_else(l: Dictionary, said: Dictionary) -> bool:
	return said.has(l.voice) and as_said(said[l.voice]) != as_said(l.text)


## Is a clip still to come for a line in this state?
static func waits(state_: String) -> bool:
	return state_ in ["missing", "changed", "again"]


## The text as it is compared: signs, spaces and large letters that nobody hears don't count.
static func as_said(text: String) -> String:
	var out := ""
	for word in spoken(text).to_lower().replace("’", "").replace("'", "").split(" ", false):
		var plain := ""
		for c in word:
			plain += "" if c in ".,;:!?…\"“”„«»()-–—" else c
		if plain != "":
			out += (" " if out != "" else "") + plain
	return out.left(MOST_TEXT)


## Without what a program reads as a direction: [whispers], <break ...>.
static func spoken(text: String) -> String:
	var out := ""
	var inside := ""
	for i in text.length():
		var c := text[i]
		if inside == "" and (c == "[" and text.find("]", i) > 0 or c == "<" and text.find(">", i) > 0):
			inside = "]" if c == "[" else ">"
			out += " "
		elif inside == "":
			out += c if c >= " " else " "
		elif c == inside:
			inside = ""
	return " ".join(out.split(" ", false))


## Does the line show a number or a name that is only known in the battle? A clip can't say that.
static func has_values(text: String) -> bool:
	var from := text.find("{")
	return from >= 0 and text.find("}", from) > from + 1


## About how long it takes to say this.
static func seconds_for(text: String, a_second := LETTERS_A_SECOND) -> float:
	return BEFORE_A_WORD + as_said(text).length() / a_second


# --- Out: for a voice program, or for somebody with a microphone ---------------------------------

## The texts of these lines, one paragraph each, in parts that such a program takes in one go: [{"text", "lines"}]. No line is torn apart.
static func for_program(all: Array, kind := "plain") -> Array:
	var how: Dictionary = FOR.get(kind, FOR.plain)
	var out := []
	var between: String = "\n\n" + (how.between + "\n\n" if how.between != "" else "")
	for l in all:
		var text: String = " ".join(l.text.replace("\n", " ").replace("\t", " ").split(" ", false))
		if l.get("by") is String and how.has(l.by) and l.by in ["shout", "thought"]:
			text = how[l.by] + " " + text
		if out.is_empty() or out[-1].lines.size() >= how.lines or out[-1].text.length() + between.length() + text.length() > how.letters:
			out.append({"text": text, "lines": [l]})
		else:
			out[-1].text += between + text
			out[-1].lines.append(l)
	return out


## A table for a sheet of any kind. A cell never begins like a sum, because those programs would work it out.
static func table(head: Array, rows: Array, between := "\t") -> String:
	var out := PackedStringArray()
	for row in [head] + rows:
		out.append(between.join(row.map(func(cell: Variant) -> String:
			var text := str(cell).replace("\t", " ").replace("\r", " ").replace("\n", " ")
			if text != "" and text[0] in "=+-@":
				text = "'" + text
			return "\"%s\"" % text.replace("\"", "\"\"") if between == "," or text.begins_with("\"") else text)))
	return "\n".join(out)


# --- Back: which clip is which line --------------------------------------------------------------

## What the name of a downloaded clip gives away: {"at": when it was made, as a text that sorts, "voice": name of the voice}, both "" if
## it isn't one of ElevenLabs'. Theirs look like ElevenLabs_2026-12-27T18_41_14_George_pre_sp100_s50_sb75.mp3.
static func from_name(file: String) -> Dictionary:
	var made := RegEx.create_from_string("(?i)elevenlabs[_ -]+(\\d{4})[_-](\\d\\d)[_-](\\d\\d)[t_ ]+(\\d\\d)[_-](\\d\\d)[_-](\\d\\d)[_ ]*(.*)$").search(file.get_file().get_basename())
	if made == null:
		return {"at": "", "voice": ""}
	var rest := made.get_string(7)
	var tail := RegEx.create_from_string("(?i)(^|_)(pre|pvc|ivc|gen|sp\\d+|s\\d+|sb\\d+|se\\d+|b|v\\d+|m\\d+|t\\d+)(_|$|\\s*\\()").search(rest)
	if tail != null:
		rest = rest.left(tail.get_start())
	return {"at": "".join(range(1, 7).map(func(i: int) -> String: return made.get_string(i))), "voice": rest.replace("_", " ").strip_edges().left(48)}


## The order in which clips were most likely made: by the hour in the name, otherwise by name, with 2 before 10.
static func in_order(files: Array) -> Array:
	var out := files.duplicate()
	out.sort_custom(func(a: String, b: String) -> bool:
		var x: String = from_name(a).at
		var y: String = from_name(b).at
		return x < y if x != y else _for_order(a).filenocasecmp_to(_for_order(b)) < 0)
	return out


# Of two files with one name the browser calls the second "name (1)", and it has to come after "name".
static func _for_order(file: String) -> String:
	var plain := file.get_file().get_basename()
	return plain if plain.ends_with(")") else plain + " (0)"


## Puts clips on lines when only the order and the lengths are known. `seconds` are the lengths of the clips, in order. Gives for each
## clip the number of its line, or -1. A line can stay without a clip and a clip without a line, but none overtakes another.
static func pair(seconds: Array, texts: Array) -> Array:
	var clips := mini(seconds.size(), MOST_PAIRS)
	var count := mini(texts.size(), MOST_PAIRS)
	var none := []
	none.resize(seconds.size())
	none.fill(-1)
	if clips == 0 or count == 0:
		return none
	var speed := LETTERS_A_SECOND
	var out := none
	# The first time with the usual speed, then with that of these clips.
	for turn in 3:
		var should := PackedFloat32Array()
		for i in count:
			should.append(seconds_for(texts[i], speed))
		out = _pair(seconds, should, clips, count) + none.slice(clips)
		var speeds := []
		for c in clips:
			if out[c] >= 0:
				speeds.append(as_said(texts[out[c]]).length() / maxf(float(seconds[c]) - BEFORE_A_WORD, 0.1))
		if speeds.is_empty():
			break
		speeds.sort()
		speed = clampf(speeds[speeds.size() / 2], 6.0, 30.0)
	return out


static func _pair(seconds: Array, should: PackedFloat32Array, clips: int, count: int) -> Array:
	var wide := count + 1
	var cost := PackedFloat32Array()
	cost.resize((clips + 1) * wide)
	var how := PackedByteArray()        # 0 together, 1 the clip stays over, 2 the line stays without
	how.resize(cost.size())
	for l in range(1, wide):
		cost[l] = l * SKIP_LINE
		how[l] = 2
	for c in range(1, clips + 1):
		cost[c * wide] = c * SKIP_CLIP
		how[c * wide] = 1
		for l in range(1, wide):
			var here := c * wide + l
			var both := cost[here - wide - 1] + wrong_by(seconds[c - 1], should[l - 1])
			var over := cost[here - wide] + SKIP_CLIP
			var without := cost[here - 1] + SKIP_LINE
			cost[here] = minf(both, minf(over, without))
			how[here] = 0 if both <= over and both <= without else (1 if over <= without else 2)
	var out := []
	out.resize(clips)
	out.fill(-1)
	var c := clips
	var l := count
	while c > 0 or l > 0:
		match how[c * wide + l]:
			0:
				c -= 1
				l -= 1
				out[c] = l
			1: c -= 1
			_: l -= 1
	return out


## How badly a length fits: 0 for exactly, about 0.5 for half or twice as long, more after that. Short ones may be off by more.
static func wrong_by(is_: float, should: float) -> float:
	var x := log((maxf(is_, 0.05) + 0.3) / (should + 0.3))
	return minf(x * x * 1.2, 4.0)


## Is a length so far off that the maker should listen to it?
static func is_odd(is_: float, should: float) -> bool:
	return wrong_by(is_, should) > 0.45
