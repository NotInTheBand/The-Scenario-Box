extends RefCounted
# Finds mistakes in a pack that a reader has opened. It says what is wrong, where, and what was perhaps meant.
# No error means: the story engine can run it. It doesn't mean that the scenario is fun or can be won.
# Nothing here trusts the shape of the data, because the file may come from a stranger.

const DEADLINE := 60          # seconds: whoever loses sooner than that sees it coming
const TIME := "^\\d{1,3}:[0-5]\\d\\z"
const COMMENT := "note"
const PLACEHOLDER_MAPS := ["", "NOT-CHOSEN-YET"]
const TOP := ["format", "version", "title", "about", "minutes", "tried_with", "needs", "map", "sides", "seats", "places", "groups", "values",
	"goals", "talks", "events", "own_steps", "stages", "briefing", "endings", "ends_by", "wiped_out", "people", "unit_types", "posts", "lists", "desk", "join_late", "difficulty", "music", "sounds", "radio", "gods_eye", "talking", "hear_from", "dismount", "with_mods", "saved_as", "next", "colours", "losses", "achievements"]
const PEOPLE := ["name", "side", "soldier", "class", "voice", "talking", "noise", "noise_pitch", "picture", "if_dead", "face", "skill", "temper", "protected", "leader", "sign"]
const ON_THE_FIELD := ["skill", "temper", "protected", "leader", "sign"]      # what only a soldier can have
const PARTS := {
	"sides": ["led_by", "name", "shares"],
	"seats": ["side", "name", "if_empty", "kind", "about", "person", "picture", "troops", "wins", "strong", "weak", "choices", "gods_eye", "host", "join_late"],
	"places": ["at", "radius", "path", "name", "around", "seen_by"],
	"groups": ["side", "units", "at", "people", "seat", "owner", "order", "waits", "rides", "name", "facing", "with", "players", "prisoner"],
	"values": ["type", "start", "least", "most", "of"],
	"goals": ["do", "text", "optional", "after", "waits", "once_open", "heard_by", "side", "place", "group", "person", "for", "share", "count", "unless_failed"],
	"talks": ["kind", "heard_by", "lines", "then_ask", "name"],
	"events": ["when", "do", "stays_true", "repeat", "stage", "off", "name", "folder"],
	"own_steps": ["blanks", "do", "name", "folder"],
	"endings": ["result", "title", "text", "side", "voice"],
	"achievements": ["title", "about", "secret", "goal", "ending", "within", "level", "lost_at_most"],
	"music": ["file", "files", "shuffle", "loudness", "once", "fade", "pause", "for"],
	"sounds": ["file", "files", "shuffle", "one", "repeat", "pause", "pause_up_to", "loudness", "at", "reach", "for", "kind", "vary", "carries"],
	"people": PEOPLE,
	"posts": ["side", "held_by", "takes", "leads", "while_vacant", "name"],
}
const TYPE := ["from", "name", "about"]          # in a unit type, besides the fields in words.json
const LINE := ["who", "say", "by", "look", "voice", "talking"]
const INNER := ["then", "else", "do", "repeat"]      # where a step holds other steps
const KINDS_OF_TALK := ["story", "battle", "chatter"]
# What a host can send to a joining player. The same numbers as in send/parcel.gd, which a test compares.
const SEND_DATA_FILES := 200
const SEND_MEDIA_FILES := 300
const SEND_DATA := 4 * 1024 * 1024
const SEND_MEDIA := 64 * 1024 * 1024
const SEND_EACH := {"json": 2 * 1024 * 1024, "ogg": 12 * 1024 * 1024, "mp3": 12 * 1024 * 1024, "wav": 12 * 1024 * 1024, "qoa": 12 * 1024 * 1024, "png": 2 * 1024 * 1024}
const MOST_COMPARED := 200000
const MOST_FILLED := 500000           # values looked up in texts
const ONLY_PICKED := "The player picks the difficulty before the battle, and it can't change afterwards."
const HOW := ["radio", "near", "shout", "thought"]

var r                       # the reader
var w := {}                 # words.json
var found: Array:
	get: return r.found

var _maps                   # map_check.gd
var _media                  # media.gd
var _map_data               # map_data.gd
var _pieces                 # pieces.gd
var _time := RegEx.create_from_string(TIME)
var _s := {}                # the scenario being checked
var _file := ""
var _used := {}             # text keys
var _people := {}
var _led := []              # the sides that people lead
var _units := {}            # every word a group may use, see `units_for` in reader.gd
var _remember := {}
var _blanks := {}           # blanks, counters and results that can be used here, with their kind
var _deep := 0              # steps inside of steps
var _in_loop := false
var _somebody := {}         # spot -> the group or person it hangs on, looked at when all events are known
var _group_people := {}     # people who are in a group
var _notice := false        # whether the condition being read has noticed somebody, so that "$seen" means something
var _noticing := {}         # everyone whose noticing is asked about
var _caused := true         # whether something can have set off the event
var _choices := {}          # value -> the answers a player can pick for it
var _own := {}              # own steps, with those of the Box that are used
var _ready_made := false    # whether the steps being read come with the Box
var _turned := false        # inside of a "not"
var _asked_again := false   # whether this condition is asked many times, so that dice in it would be thrown each time
var _script                 # script.gd, which reads the sums
var _versions               # share/versions.gd
var _sums := {}             # sums that were read
var _it := false            # whether "$it" means something here
var _hidden := RegEx.create_from_string("[\\x00-\\x09\\x0b-\\x1f\\x7f-\\x9f\\x{202a}-\\x{202e}\\x{2066}-\\x{2069}]")
var _joined := {}           # lists of names put together from several parts, kept while one scenario is checked
var _uses_of := {}          # own step -> {"used": names of own steps in it, "waits", "with": what it does with its blanks, "sends": blank -> whether it comes again -> such a step}
var _good_texts := {}       # keys of texts in which nothing was wrong, with whether values are filled in there. Kept while one scenario is checked
var _filled := 0            # how many values in texts were looked up
var _quiet := false         # nothing is said, because it was said before
var _seen := {}             # what events do: "send:column", "ended:won" ...


## `load_part` gives one of the Box's own scripts by its path, such as "format/map_check.gd".
func setup(reader, load_part: Callable) -> void:
	r = reader
	w = reader.words_list
	_media = load_part.call("format/media.gd")
	_maps = load_part.call("format/map_check.gd").new()
	_map_data = load_part.call("format/map_data.gd").new()
	_map_data.setup(w)
	_map_data.relief = load_part.call("format/relief.gd")
	_map_data.fords = load_part.call("format/fords.gd")
	_maps.setup(_map_data)
	_script = load_part.call("format/script.gd").new()
	_script.setup(w)
	_versions = load_part.call("share/versions.gd")
	_pieces = load_part.call("format/pieces.gd").new()
	_pieces.setup(reader, _maps, null)


## Checks everything in the pack. True if there are no errors.
func check() -> bool:
	_used = {}
	_complained = {}
	_compared = 0
	_filled = 0
	_sums = {}
	r.sums = {}
	_file = "pack.json"
	_format(r.pack)
	_unknown("", r.pack, ["format", "needs_box", "languages", "campaigns", "scenarios", "pieces", "people", "unit_types", "harmless_mods", "name", "sending", "pages", "changes", "clips"])
	if r.pack.has("sending"):
		_known("sending", r.pack.sending, _as_set(["yes", "no"]), "answer")
	_sharing()
	if r.files.has("mod.json"):
		var mod = JSON.parse_string(r.bytes("mod.json").get_string_from_utf8())
		var needs = mod.get("depends", []) if mod is Dictionary else []
		_file = "mod.json"
		if not needs is Array or not "scenario_box" in needs:
			_say("warning", "depends", "It should say \"depends\": [\"scenario_box\"], so that players without the Box are told what is missing.")
		if mod is Dictionary and mod.has("version") and not _versions.is_good(mod.version):
			_say("warning", "version", "This should be numbers with dots, such as \"1.0\" or \"0.2.1\". Nobody can tell otherwise which of two versions is newer.")
	else:
		_file = "mod.json"
		_say("warning", "", "This file is missing. Without it, the folder isn't found as a mod.")
	_file = "pack.json"
	if r.pack.has("clips") and r.with_pieces:
		_clips()
	_people = _dict(r.pack, "people", "people")
	if _people.size() > r.limit("people", 1000):
		_say("error", "people", "There are %d people, at most %d." % [_people.size(), r.limit("people", 1000)])
		return false
	_units = r.units_for(r.unit_types({}))
	for n in _people:
		_person(n, _people, "people." + n)
	_unit_types(_dict(r.pack, "unit_types", "unit_types"), {})
	for lang in r.texts:
		_file = "text/%s.json" % lang
		for key in r.texts[lang] if not r.stopped else {}:
			_letters(key, r.texts[lang][key])
	for n in r.campaigns if not r.stopped else {}:
		_campaign(n)
	for n in r.scenarios:
		if r.stopped:
			return false
		_scenario(n)
	for n in r.pieces:
		_file = "pieces/%s.json" % n
		for f in _pieces.check(r.pieces[n]):
			# Only the editor uses pieces, so a broken one doesn't stop anybody from playing.
			_put_down("warning" if f.level == "error" else f.level, f)
	_file = "text/%s.json" % r.main_language()
	for key in r.texts.get(r.main_language(), {}):
		if not _used.has(key):
			_say("note", key, "Nothing uses this text.")
	var named = r.pack.get("scenarios", [])
	for path in r.files:
		var n := scenario_of(path)
		if n != "" and path.get_extension() == "json" and named is Array and not n in named:
			_file = path
			_say("warning", "", "pack.json doesn't name this scenario under \"scenarios\", so nobody can play it.")
		if path.get_extension() == "png":
			var size: Vector2i = r.png_size(path)
			if size.x < 1 or size.y < 1 or size.x > r.MOST_PIXELS or size.y > r.MOST_PIXELS:
				_file = path
				_say("error", "", "This picture can't be read, or is larger than %d x %d." % [r.MOST_PIXELS, r.MOST_PIXELS])
	if r.absent.is_empty() and not _is(r.pack.get("sending"), "no"):
		_can_be_sent()
	return errors() == 0


# A joining player gets the scenario from the host. One that is too large can still be played, so these are only warnings.
func _can_be_sent() -> void:
	var data := []
	for path in r.files:
		if path == "pack.json" or path.get_extension() == "json" and path.count("/") == 1 and path.get_slice("/", 0) in ["campaigns", "scenarios", "text"]:
			data.append(path)
	_file = "pack.json"
	_too_much("text files (.json)", data, SEND_DATA_FILES, SEND_DATA)
	var people := {}
	_media_in(r.pack.get("people", {}), people)
	for n in r.scenarios:
		var named := people.duplicate()
		_media_in(r.scenarios[n], named)
		_file = "scenarios/%s.json" % n
		var inside := named.keys().filter(func(path): return path.begins_with("media/"))
		_too_much("voices and pictures", inside, SEND_MEDIA_FILES, SEND_MEDIA)
		for path in named:
			if not path in inside:
				_say("warning", "", "%s isn't in the folder \"media\", so this scenario can't be sent to joining players." % path)


func _too_much(what: String, paths: Array, most_files: int, most: int) -> void:
	var sum := 0
	var without := " They play without the largest." if most == SEND_MEDIA else ""      # as `left_out` in send/parcel.gd does it
	for path in paths:
		sum += r.files[path]
		var each: int = SEND_EACH[path.get_extension()]
		if r.files[path] > each:
			_say("warning", "", "Too large to send to joining players: %s has %.1f MB, at most %d.%s" % [path, r.files[path] / 1048576.0, each / 1048576, "" if path.get_extension() == "json" else " They play without it."])
	if sum > most:
		_say("warning", "", "Too large to send to joining players: %.1f MB of %s, at most %d.%s" % [sum / 1048576.0, what, most / 1048576, without])
	if paths.size() > most_files:
		_say("warning", "", "Too much to send to joining players: %d %s, at most %d.%s" % [paths.size(), what, most_files, without])


func _media_in(x, named: Dictionary) -> void:
	if not r.files.keys().any(func(path: String) -> bool: return path.get_extension() != "json"):
		return
	_look_for_media(x, named)


func _look_for_media(x, named: Dictionary) -> void:
	if x is Dictionary:
		for v in x.values():
			_look_for_media(v, named)
	elif x is Array:
		for v in x:
			_look_for_media(v, named)
	elif x is String and r.files.has(x) and x.get_extension() != "json":
		named[x] = true


func errors() -> int:
	return found.reduce(func(sum, f): return sum + int(f.level == "error"), 0)


## The errors that keep this scenario from being played: its own, and those outside of all scenarios. The page and the battle both ask this.
func stops(scenario: String) -> Array:
	return found.filter(func(f): return keeps_from_playing(f) and (scenario_of(f.file) in ["", scenario]))


## Whether this finding is a mistake with which nobody may play. A sound or picture that is missing is one for the maker
## only: the text of a voice is there, a queue goes on with its next track, and the rest is silence.
static func keeps_from_playing(f: Dictionary) -> bool:
	return f.level == "error" and not f.get("goes_on", false)


## The scenario that this file is, or "".
static func scenario_of(file: String) -> String:
	return file.get_file().get_basename() if file.begins_with("scenarios/") else ""


func as_text() -> String:
	var out := ""
	for f in found:
		out += "%-8s%s%s: %s%s\n" % [f.level, f.file, " " + f.where if f.where != "" else "", f.text, " Did you mean \"%s\"?" % f.near if f.has("near") else ""]
	var others: int = found.size() - errors()
	return out + "%d error%s, %d other remark%s\n" % [errors(), "" if errors() == 1 else "s", others, "" if others == 1 else "s"]


# --- Campaigns

func _campaign(n: String) -> void:
	_file = "campaigns/%s.json" % n
	var c: Dictionary = r.campaigns[n]
	_format(c)
	_unknown("", c, ["format", "title", "about", "start", "remember", "carry", "missions"])
	_text("title", c.get("title"))
	if c.has("about"):
		_text("about", c.about)
	_values(_dict(c, "remember", "remember"), "remember")
	var carry := _dict(c, "carry", "carry")
	if carry.has("people"):
		for p in _list(carry.people, "carry.people"):
			_known("carry.people", p, _people, "person")
	if carry.has("if_dead"):
		_known("carry.if_dead", carry.if_dead, {"gone": 1, "wounded": 1, "replaced": 1}, "choice")
	var missions := _dict(c, "missions", "missions")
	if not _known("start", c.get("start"), missions, "mission"):
		return
	var reached := {}
	var todo := [c.start]
	while not todo.is_empty():
		var m = todo.pop_back()
		if reached.has(m):
			continue
		reached[m] = true
		var at := "missions.%s" % m
		var mission := _entry(missions, m, at)
		_known(at, mission.get("scenario"), r.scenarios, "scenario")
		var s = r.scenarios.get(mission.get("scenario"), {})
		if s.get("sides") is Dictionary and s.sides.values().filter(func(x): return x is Dictionary and _is(x.get("led_by"), "players")).size() > 1:
			_say("error", at, "In a mission of a campaign, players lead only one side.")
		var endings := {"won": 1, "lost": 1}
		if s.get("endings") is Dictionary:
			endings.merge(s.endings)
		var always := {}
		for way in _list(mission.get("next"), at + ".next"):
			if not way is Dictionary:
				_say("error", at + ".next", "Every way on is written as { \"ended\": \"won\", \"to\": \"...\" }.")
				continue
			_known(at + ".next", way.get("ended"), endings, "ending")
			if not way.has("if"):
				always[way.get("ended")] = true
			else:
				_known(at + ".next", way["if"].get("value") if way["if"] is Dictionary else null, _dict(c, "remember", "remember"), "remembered value")
				for k in ["at_least", "at_most"]:
					if way["if"] is Dictionary and way["if"].has(k) and not _is_number(way["if"][k]):
						_say("error", at + ".next", "\"%s\" is a number." % k)
			if not way.get("to") in ["end", "retry"] and _known(at + ".next", way.get("to"), missions, "mission"):
				todo.append(way.to)
		for how in ["won", "lost"]:
			if not always.has(how):
				_say("error", at + ".next", "It doesn't say where to go when the mission is %s." % how)
	for m in missions:
		if not reached.has(m):
			_say("warning", "missions.%s" % m, "No path through the campaign leads here.")


# --- One scenario

func _scenario(n: String) -> void:
	_file = "scenarios/%s.json" % n
	_s = r.scenarios[n]
	_seen = {}
	_own = r.ready_steps(_s).merged(_part("own_steps"))
	_somebody = {}
	_noticing = {}
	_group_people = {}
	_joined = {}
	_good_texts = {}
	_uses_of = {}
	_format(_s)
	_unknown("", _s, TOP)
	_text("title", _s.get("title"))
	if _s.has("about"):
		_text("about", _s.about)
	if _s.has("minutes") and (not _is_number(_s.minutes) or _s.minutes <= 0 or _s.minutes > 600):
		_say("error", "minutes", "This is a number of minutes, up to 600.")
	if _s.has("version") and not _s.version is String:
		_say("error", "version", "The version is written in quotes, like \"1.0\".")
	_talking("", _s)
	for n_ in _list(_s.get("tried_with", []), "tried_with"):
		if not _is_whole(n_):
			_say("error", "tried_with", "This is a list of whole numbers.")
	if _s.has("with_mods"):
		_with_mods()
	if _s.has("saved_as") and not (_s.saved_as is String and _s.saved_as in ["battle", "notes"]):
		_say("error", "saved_as", "This is \"battle\" or \"notes\".")
	if _s.has("colours") and not _is(_s.colours, "by_side"):
		_say("error", "colours", "This is \"by_side\", or it is left out.")
	if _s.has("losses"):
		_yes_no("losses", _s.losses)
	if _s.has("next"):
		_goes_on(n)
	if _s.has("hear_from") and _known("hear_from", _s.hear_from, w.hear_from, "place to hear from") and _is(_s.hear_from, "own"):
		_who_hears()
	if _s.has("dismount"):
		_yes_no("dismount", _s.dismount)
	if _s.has("desk"):
		_desk(_s.desk)
	for need in _list(_s.get("needs", []), "needs"):
		_known("needs", need, w.needs, "need")
	var map := _dict(_s, "map", "map")
	if not map.get("code") is String:
		_say("error", "map", "The map needs a \"code\".")
	elif map.code in PLACEHOLDER_MAPS:
		_say("warning", "map", "No map has been chosen yet.")
	elif RegEx.create_from_string("^[A-Z][0-9A-Z]-.*[0-9]").search(map.code.strip_edges()) == null or map.code == "MADE-UP-CODE":
		_say("warning", "map", "\"%s\" doesn't look like a map code of the game. Take one that the game shows for a map." % map.code.left(40))
	# Everything below compares things with each other. With far too many of them it would take minutes, also on the Scenarios page.
	if ["groups", "places", "events", "talks", "values", "goals", "posts", "lists", "people", "sides", "seats", "endings", "own_steps", "music", "sounds", "achievements"].map(_too_many).has(true):
		return
	for f in _maps.check(_s):
		_put_down(f.level, f)
	_town_names(map)
	_remember = {}
	var campaigns := 0
	for c in r.campaigns.values():
		if r._uses(c, n) and c.get("remember") is Dictionary:
			_remember = c.remember if campaigns == 0 else _both(_remember, c.remember)
			campaigns += 1
	var shared: Dictionary = r.pack.people if r.pack.get("people") is Dictionary else {}
	_people = shared.duplicate()
	_people.merge(_part("people"), true)
	_joined = {}                    # what was kept so far didn't know the campaign
	_good_texts = {}
	for part in PARTS:
		for e in _part(part):
			if not r.is_name(e):
				_say("error", part, "\"%s\" isn't a name. Names are small letters, digits and _, and begin with a letter." % str(e).left(60))
			elif _part(part)[e] is Dictionary:
				_unknown("%s.%s" % [part, e], _part(part)[e], PARTS[part])
			else:
				_say("error", "%s.%s" % [part, e], "This has to be an entry with { }.")
	_unit_types(_part("unit_types"), _s)
	_units = r.units_for(r.unit_types(_s))
	if _s.has("gods_eye"):
		_gods_eye()
	for e in _part("people"):
		_person(e, _people, "people." + e)
	_lists()
	_sides_and_seats()
	_places()
	_values(_part("values"), "values")
	for v in _part("values"):
		if _remember.has(v):
			_say("error", "values.%s" % v, "The campaign already remembers something with this name.")
	_endings()
	_stages()
	_goals()
	_posts()
	for t in _part("talks"):
		_talk("talks.%s" % t, _entry(_part("talks"), t))
	_own_steps()
	_events()
	_groups()
	_on_the_field()
	_briefing()
	_radio()              # before the music, because a station is a way to hear it
	_music()
	_sounds()
	_achievements()
	_can_end()


# Where the maker put things in the window. Only its size matters: nothing else reads it.
func _desk(desk) -> void:
	if not desk is Dictionary or not desk.get("nodes", {}) is Dictionary or not desk.get("folded", []) is Array:
		_say("error", "desk", "This has to be { \"nodes\": { ... }, \"folded\": [ ... ] }. It can be left out.")
		return
	var spots := 0
	for id in desk.get("nodes", {}):
		spots += desk.nodes[id].size() if desk.nodes[id] is Dictionary else 1
	if spots > r.limit("desk_positions", 2000) or desk.get("folded", []).size() > r.limit("desk_positions", 2000):
		_say("error", "desk", "There are more than %d positions." % r.limit("desk_positions", 2000))
	# What each clip said when it was made and who said it, and which voice each person had.
	var voices = desk.get("voices", {})
	if not voices is Dictionary or ["said", "who", "names"].any(func(part): return not voices.get(part, {}) is Dictionary):
		_say("error", "desk.voices", "This has to be { \"said\": { ... }, \"who\": { ... }, \"names\": { ... } }. It can be left out.")
	elif voices.get("said", {}).size() + voices.get("names", {}).size() > r.limit("desk_positions", 2000):
		_say("error", "desk.voices", "There are more than %d notes." % r.limit("desk_positions", 2000))


# The names that only the maker reads.
func _labels(at: String, e: Dictionary) -> void:
	for key in ["name", "folder"]:
		if e.has(key):
			_letters("%s.%s" % [at, key], e[key])
			if e[key] is String and e[key].length() > r.limit("name_letters", 48):
				_say("error", "%s.%s" % [at, key], "This has more than %d letters." % r.limit("name_letters", 48))


func _sides_and_seats() -> void:
	var sides := _part("sides")
	_led = []
	for n in sides:
		var side := _entry(sides, n)
		if side.has("name"):
			_text("sides.%s" % n, side.name)
		if _known("sides.%s.led_by" % n, side.get("led_by"), w.led_by, "leader") and side.led_by == "players":
			_led.append(n)
		if side.has("shares") and not side.shares is bool:
			_say("error", "sides.%s.shares" % n, "`shares` has to be true or false.")
		elif _is(side.get("shares"), true) and not _is(side.get("led_by"), "players"):
			_say("remark", "sides.%s.shares" % n, "Nobody can share their men here, because the AI leads this side.")
		if _part("groups").has(n) or _part("seats").has(n):
			_say("error", "sides.%s" % n, "A side can't have the same name as a group or a seat.")
		if n == "everyone":
			_say("error", "sides.%s" % n, "This name is taken: it means every player.")
	if sides.size() > r.limit("sides", 6):
		_say("error", "sides", "There are %d sides, at most %d." % [sides.size(), r.limit("sides", 6)])
	_choices = {"difficulty": w.difficulty.levels}
	_difficulty()
	var seats := _part("seats")
	if seats.is_empty():
		_say("error", "seats", "There is no seat, so nobody could play.")
	var hosts := []
	for n in seats:
		var at := "seats.%s" % n
		var seat := _entry(seats, n)
		var above: bool = seat.has("gods_eye") and not seat.has("side")       # leads nobody, only from above
		if not above and _known(at, seat.get("side"), sides, "side") and not _led.is_empty() and not _is(_entry(sides, seat.side).get("led_by"), "players"):
			_say("error", at, "A seat has to be on a side that is led by \"players\".")
		_text(at, seat.get("name"))
		if _part("groups").has(n) or n == "everyone":
			_say("error", at, "A seat can't have the same name as a group, nor be called \"everyone\".")
		if seat.has("if_empty") and not seat.if_empty in ["ai", "leave_out"]:
			if _known(at + ".if_empty", seat.if_empty, seats, "seat") and not _entry(seats, seat.if_empty).has("side") and _entry(seats, seat.if_empty).has("gods_eye"):
				_say("error", at + ".if_empty", "\"%s\" is on no side, so it can't take over anybody's groups." % seat.if_empty)
		if above and seat.has("if_empty"):
			_say("warning", at + ".if_empty", "This does nothing, because the role has no groups that somebody could take over.")
		if seat.has("gods_eye") and not _not_yet(at + ".gods_eye", w.parts.seats.fields.gods_eye, "gods_eye"):
			_eye_of_role(at + ".gods_eye", seat.gods_eye, n)
		if seat.has("host") and not _not_yet(at + ".host", w.parts.seats.fields.host, "host"):
			_yes_no(at + ".host", seat.host)
			if _is(seat.host, true):
				hosts.append(n)
		if not seat.has("gods_eye") and not _part("groups").values().any(func(g): return g is Dictionary and _is(g.get("seat"), n)) and not _led.is_empty():
			_say("warning", at, "This seat has no group, so its player has nobody to lead.")
		_role(at, seat)
	if hosts.size() > 1:
		_say("error", "seats.%s.host" % hosts[1], "Only one role can be the host's, and \"%s\" is it already." % hosts[0])
	var no_side: bool = not seats.is_empty() and seats.keys().all(func(m): return not _entry(seats, m).has("side"))
	for n in sides:
		var here := seats.keys().filter(func(m): return _is(_entry(seats, m).get("side"), n)).size()
		if here == 0 and (_against() or no_side) and n in _led:
			_say("error", "sides.%s" % n, "This side is led by \"players\", but it has no seat.")
	if _s.has("join_late"):
		_not_yet("join_late", w.parts.seats.fields.join_late, "join_late")


# Which scenario of this pack is offered after a victory.
func _goes_on(this: String) -> void:
	# The editor opens one scenario at a time, but knows the files of the others.
	var there: Dictionary = r.scenarios.duplicate()
	for path in r.files:
		if path.get_extension() == "json" and scenario_of(path) != "":
			there[scenario_of(path)] = {}
	if not _s.next is String:
		_known("next", _s.next, there, "scenario")
	elif not there.has(_s.next):
		# It can still be played, so this stops nobody.
		_say("warning", "next", "This pack has no scenario called \"%s\", so nothing is offered after a victory." % _s.next.left(60), _near(_s.next, there))
	elif _s.next == this:
		_say("error", "next", "A scenario can't be followed by itself. The closing screen offers to play it again anyway.")
	elif r.pack.get("scenarios") is Array and not _s.next in r.pack.scenarios:
		_say("warning", "next", "pack.json doesn't name this scenario under \"scenarios\", so nobody can play it.")


## What the host may change from above during the battle.
# Mods that play along, each with data that only it can read. So we look only whether it is too much.
func _with_mods() -> void:
	var mods := _dict(_s, "with_mods", "with_mods")
	if mods.size() > r.limit("with_mods", 8):
		_say("error", "with_mods", "At most %d mods can play along." % r.limit("with_mods", 8))
		return
	for id in mods:
		var at := "with_mods.%s" % str(id).left(60)
		if not r.is_mod_id(id):
			_say("error", "with_mods", "\"%s\" isn't the id of a mod. It is the \"id\" in its mod.json." % str(id).left(60))
		elif not mods[id] is Dictionary:
			_say("error", at, "This is what the mod gets to read, in { }. It can be empty.")
		elif _values_in(mods[id], r.limit("mod_data_values", 5000)) < 0 or JSON.stringify(mods[id]).length() > r.limit("mod_data_kb", 64) * 1024:
			_say("error", at, "This is too much for one mod: at most %d KB and %d values, 16 levels deep." % [r.limit("mod_data_kb", 64), r.limit("mod_data_values", 5000)])


# How many more values may come, or less than 0.
func _values_in(x, left: int, deep := 0) -> int:
	left -= 1
	if left < 0 or deep > 16:
		return -1
	for inside in x.values() if x is Dictionary else x if x is Array else []:
		left = _values_in(inside, left, deep + 1)
		if left < 0:
			return -1
	return left


func _gods_eye() -> void:
	if _is(_s.gods_eye, "yes") or _is(_s.gods_eye, "no"):
		return
	if _s.gods_eye is Dictionary:
		_eye_limits("gods_eye", _s.gods_eye, "")
		return
	if not _s.gods_eye is Array:
		_say("error", "gods_eye", "This is \"yes\", \"no\", or a list of what is allowed, as in %s." % JSON.stringify(w.gods_eye.example))
		return
	_eye_parts("gods_eye", _s.gods_eye, "Nothing is in this list. If Gods Eye View shouldn't be there, write \"no\".")


# A role without it just doesn't name it. So there is no "no" here.
func _eye_of_role(at: String, eye, seat: String) -> void:
	if eye is Dictionary:
		_eye_limits(at, eye, seat)
		if not _is(_s.get("gods_eye"), "no"):
			_say("remark", at, "This role has limits, but the host in another role still has Gods Eye View without them. Write \"gods_eye\": \"no\" in the scenario if nobody else should have it.")
	elif eye is Array:
		_eye_parts(at, eye, "Nothing is in this list. Leave out \"gods_eye\" if the role shouldn't have Gods Eye View.")
	elif not _is(eye, "yes"):
		_say("error", at, "For a role this is \"yes\" or a list of what it may do, as in %s." % JSON.stringify(w.gods_eye.example))


func _eye_parts(at: String, eye: Array, if_empty: String) -> void:
	if eye.is_empty():
		_say("error", at, if_empty)
	for i in mini(eye.size(), w.gods_eye.parts.size() + 1):
		_known("%s[%d]" % [at, i], eye[i], w.gods_eye.parts, "part of Gods Eye View")
	if eye.size() > w.gods_eye.parts.size():
		_say("error", at, "There are only %d parts. Name each once." % w.gods_eye.parts.size())


# What can be done from above, and what it costs. `seat`: whose limits, "" for those of the scenario.
func _eye_limits(at: String, eye: Dictionary, seat: String) -> void:
	var about: Dictionary = w.gods_eye.limits
	if about.get("soon", false):
		_say("error", at, "Limits for Gods Eye View are planned, but this version of the Box doesn't know them yet.")
		return
	_unknown(at, eye, ["resources", "can"])
	var resources := _dict(eye, "resources", at + ".resources")
	var can := _dict(eye, "can", at + ".can")
	if resources.size() > r.limit("eye_resources", 4) or can.size() > r.limit("eye_helps", 12):
		_say("error", at, "At most %d resources and %d entries under \"can\"." % [r.limit("eye_resources", 4), r.limit("eye_helps", 12)])
		return
	if can.is_empty():
		_say("error", at + ".can", "Nothing is allowed here. Say under \"can\" what may be done.")
	for n in resources:
		_eye_resource("%s.resources.%s" % [at, str(n).left(60)], n, _entry(resources, n, "%s.resources.%s" % [at, str(n).left(60)]))
	var paid := {}
	var runs_out := false
	var taken := {}           # "side unit": the entry that brings it
	for n in can:
		var spot := "%s.can.%s" % [at, str(n).left(60)]
		if not r.is_name(n):
			_say("error", spot, "\"%s\" isn't a name. Names are small letters, digits and _, and begin with a letter." % str(n).left(60))
			continue
		var e := _entry(can, n, spot)
		_eye_help(spot, e, seat, resources, taken, str(n))
		for x in e.costs if e.get("costs") is Dictionary else {}:
			paid[x] = true
			runs_out = true
		runs_out = runs_out or ["most", "rest", "places"].any(func(f): return e.has(f))
	if not _s.has("wiped_out") and can.values().any(_brings_for_players.bind(seat)):
		_say("remark", at, "New men can be brought in here, but the battle is still lost 10 seconds after the players have nobody left to lead. Write \"wiped_out\": \"goes_on\" in the scenario if help may still come, and let an event say when it is lost.")
	for n in resources:
		if not paid.has(n):
			_say("remark", "%s.resources.%s" % [at, str(n).left(60)], "Nothing costs this.")
	if not runs_out and not can.is_empty():
		_say("remark", at, "Nothing here ever runs out: no price, no \"most\", no \"rest\" and no \"places\".")


# Whether this brings men to a side that people lead.
func _brings_for_players(e, seat: String) -> bool:
	if not e is Dictionary or not _is(e.get("do"), "bring"):
		return false
	var said = e.get("side", _entry(_part("seats"), seat).get("side", "") if seat != "" else "")
	var sides: Array = said if said is Array else [said] if said is String and said != "" else _part("sides").keys()
	return sides.any(func(side) -> bool: return side is String and _part("sides").has(side) and _is(_entry(_part("sides"), side).get("led_by"), "players"))


func _eye_resource(at: String, n, e: Dictionary) -> void:
	var fields: Dictionary = w.gods_eye.limits.resources.fields
	_unknown(at, e, fields.keys())
	_text(at + ".name", e.get("name"))
	if e.has("sign"):
		_known(at + ".sign", e.sign, _as_set(fields.sign.kind.split("|")), "sign")
	if e.has("each_minute"):
		_eye_number(at, e, "each_minute", fields, false)
		# The resource is one number, so it comes back once. Two amounts leave a maker wondering which one it is.
		for whose in [_s] + _part("seats").values():
			var eye = whose.get("gods_eye") if whose is Dictionary else null
			var other = eye.resources.get(n) if eye is Dictionary and eye.get("resources") is Dictionary else null
			if other is Dictionary and _is_number(other.get("each_minute")) and _is_number(e.each_minute) and other.each_minute > e.each_minute:
				_say("remark", at + ".each_minute", "Another role says %s for the same resource. It comes back once for all of them, and the larger number counts." % str(other.each_minute).left(12))
				break
	if _known(at, n, _part("values"), "value"):
		var v := _entry(_part("values"), n)
		if not _is(v.get("type"), "number"):
			_say("error", at, "\"%s\" isn't a number in \"values\", so nobody can pay with it." % n)
		elif not _is_number(v.get("least")) or v.least != 0:
			_say("error", at, "\"%s\" needs \"least\": 0 in \"values\", because nobody can pay with what isn't there." % n)


func _eye_number(at: String, e: Dictionary, field: String, fields: Dictionary, whole := true) -> void:
	if not _is_number(e[field]) or whole and not _is_whole(e[field]):
		_say("error", "%s.%s" % [at, field], "This has to be a %snumber." % ("whole " if whole else ""))
	elif e[field] < fields[field].least or e[field] > fields[field].most:
		_say("error", "%s.%s" % [at, field], "This has to be a number from %d to %d." % [fields[field].least, fields[field].most])


func _eye_help(at: String, e: Dictionary, seat: String, resources: Dictionary, taken: Dictionary, name: String) -> void:
	var fields: Dictionary = w.gods_eye.limits.can.fields
	if not _known(at + ".do", e.get("do"), w.gods_eye.limits["do"], "kind of help"):
		return
	var may: Array = w.gods_eye.limits["do"][e["do"]].may
	_unknown(at, e, fields.keys())
	for f in fields:
		if e.has(f) and not f in ["do", "name", "costs", "most", "rest"] and not f in may:
			_say("warning", "%s.%s" % [at, f], "This does nothing together with \"%s\"." % e["do"])
	if e.has("name"):
		_text(at + ".name", e.name)
	for x in _dict(e, "costs", at + ".costs"):
		var spot := "%s.costs.%s" % [at, str(x).left(60)]
		var price = e.costs[x]
		if not _known(spot, x, resources, "resource"):
			continue
		if not _is_whole(price) or price < 0:
			_say("error", spot, "A price is a whole number from 0.")
		elif _is_number(_entry(_part("values"), x).get("most")) and price > _entry(_part("values"), x).most:
			_say("error", spot, "Nobody can ever pay this: there are never more than %s." % _script._number(_entry(_part("values"), x).most))
	if e.has("for_each"):
		_known(at + ".for_each", e.for_each, {"time": 1, "man": 1, "vehicle": 1}, "way to count")
	for f in ["most", "enemy_at_least", "count"]:
		if e.has(f):
			_eye_number(at, e, f, fields)
	for f in ["rest", "for"]:
		if e.has(f):
			_a_time("%s.%s" % [at, f], e[f])
	if e.has("size"):
		_known(at + ".size", e.size, w.sizes, "size")
	var places := _eye_names(at, e, "places", _part("places"), "place", r.limit("places", 300))
	var own := str(_entry(_part("seats"), seat).get("side", "")) if seat != "" else ""
	var sides: Array = [own] if own != "" else []
	if e.has("side"):
		sides = _eye_names(at, e, "side", _part("sides"), "side", r.limit("sides", 6))
		if _is(e["do"], "lay_mines") and e.side is Array:
			_say("error", at + ".side", "Mines belong to one side. Write its name without a list.")
	elif seat != "" and own == "" and e["do"] in ["bring", "lay_mines"]:
		_say("error", at, "This role is on no side, so say with \"side\" whose they are.")
	if e["do"] != "bring":
		return
	if not e.has("units"):
		_say("error", at + ".units", "Say here which units can be brought in, as in [\"rifles\", \"mg\"].")
	for unit in _eye_names(at, e, "units", _units, "unit", r.limit("eye_units", 80)):
		for side in sides if not sides.is_empty() else [""]:
			var key := "%s %s" % [side, unit]
			if taken.get(key, name) != name:
				_say("error", at + ".units", "\"%s\" is in \"%s\", too. Then nobody knows which price counts." % [unit, taken[key]])
			taken[key] = name
		if e.has("costs") and e.get("for_each") is String and e.for_each in ["man", "vehicle"] and (_units[unit].get("vehicle", false) == true) != (e.for_each == "vehicle"):
			_say("remark", at + ".for_each", "The price is for each %s, and \"%s\" is a %s, so it costs as much as one. An entry of its own can give it another price." % [e.for_each, unit, "vehicle" if e.for_each == "man" else "squad on foot"])
	if not e.has("led_by"):
		return
	if e.led_by is Dictionary:
		if places.is_empty():
			_say("error", at + ".led_by", "A table goes by \"places\", and there are none here.")
		for place in e.led_by:
			if not place in places:
				_say("error", at + ".led_by", "\"%s\" isn't one of \"places\" here." % str(place).left(60), _near(str(place), places))
			_eye_leader("%s.led_by.%s" % [at, str(place).left(60)], e.led_by[place], sides)
		for place in places:
			if not e.led_by.has(place):
				_say("error", at + ".led_by", "It doesn't say who leads those at \"%s\"." % place)
	else:
		_eye_leader(at + ".led_by", e.led_by, sides)


func _eye_leader(at: String, who, sides: Array) -> void:
	if who is String and who in ["me", "ai"]:
		return
	if _known(at, who, _part("seats"), "seat") and not sides.is_empty() and sides.any(func(s): return not _is(_entry(_part("seats"), who).get("side"), s)):
		_say("error", at, "\"%s\" isn't on the side of those who are brought in here." % who)


# The names in a field that takes one or a list, without the wrong ones.
func _eye_names(at: String, e: Dictionary, field: String, among: Dictionary, what: String, most: int) -> Array:
	if not e.has(field):
		return []
	var spot := "%s.%s" % [at, field]
	var all: Array = [e[field]] if field == "side" and e[field] is String else _list(e[field], spot)
	if all.is_empty():
		_say("error", spot, "Nothing is in this list.")
	if all.size() > most:
		_say("error", spot, "At most %d fit in here." % most)
		return []
	return all.filter(func(x): return _known(spot, x, among, what))


# The numbers that somebody pays with, for whom they are something else already.
func _eye_pays_with(value: String) -> bool:
	var all := [_s.get("gods_eye")] + _part("seats").values().map(func(s): return s.get("gods_eye") if s is Dictionary else null)
	return all.any(func(eye): return eye is Dictionary and eye.get("resources") is Dictionary and eye.resources.has(value))


## What each level changes, for our side and for theirs.
func _difficulty() -> void:
	if not _s.has("difficulty") or _is(_s.difficulty, "none"):
		return
	if not _s.difficulty is Dictionary:
		_say("error", "difficulty", "This is \"none\", or says what a level changes, as in %s." % JSON.stringify(w.difficulty.example))
		return
	if _against():
		_say("warning", "difficulty", "People play against each other, so there is only one level and this does nothing.")
	for level in _s.difficulty:
		var at := "difficulty.%s" % str(level).left(60)
		if _is(level, "says"):
			_levels_say()
			continue
		if _is(level, "begins"):
			_known(at, _s.difficulty[level], w.difficulty.levels, "level")
			continue
		if _is(level, "normal"):
			_say("error", at, "Normal is the battle as you made it, so nothing can be changed here.")
			continue
		if not _known("difficulty", level, w.difficulty.usual, "level"):
			continue
		var changes := _entry(_s.difficulty, level, at)
		_unknown(at, changes, ["ours", "theirs"])
		for whose in ["ours", "theirs"]:
			var fields := _dict(changes, whose, "%s.%s" % [at, whose])
			for f in fields:
				var spot := "%s.%s.%s" % [at, whose, str(f).left(60)]
				if not w.unit_types.fields.get(f, {}).get("type", "") == "percent":
					var may: Array = w.unit_types.fields.keys().filter(func(x): return w.unit_types.fields[x].type == "percent")
					_say("error", spot, "A level can only change \"%s\"." % "\", \"".join(may), _near(str(f), may))
				else:
					_type_field(spot, fields[f], f, {"vehicle": false})


## One sentence for each level, for the player who picks one.
func _levels_say() -> void:
	var says := _dict(_s.difficulty, "says", "difficulty.says")
	for level in says:
		var at := "difficulty.says.%s" % str(level).left(60)
		if not _known("difficulty", level, w.difficulty.levels, "level"):
			continue
		_text(at, says[level])
		var letters: int = r.words(says[level]).length()
		if letters > r.limit("level_letters", 90):
			_say("error", at, "This sentence has %d letters, at most %d. It stands below the buttons for the level." % [letters, r.limit("level_letters", 90)])


## Whether people lead more than one side, and so play against each other.
func _against() -> bool:
	return _led.size() > 1


## How to write one of the sides that people lead: `"side": "west" or "east"`.
func _one_of_led() -> String:
	return "\"side\": " + " or ".join(_led.slice(0, 6).map(func(n): return "\"%s\"" % n))


## The side that something counts for has to be one that people lead.
func _for_players(at: String, side) -> bool:
	if not _known(at, side, _part("sides"), "side"):
		return false
	if not side in _led:
		_say("error", at, "No player is on this side.")
	return side in _led


## Between sides that people lead, what isn't meant for anybody in particular is seen by the enemy too.
func _seen_by_both(at: String, entry: Dictionary, key: String) -> void:
	if _against() and not entry.has(key):
		_say("warning", at, "Every side gets this, so the enemy does as well. Say for whom it is with \"%s\", or write \"%s\": \"everyone\"." % [key, key])


## What players read about a role before they take it, and what they can pick inside of it.
func _role(at: String, seat: Dictionary) -> void:
	for key in ["kind", "troops", "wins", "strong", "weak"]:
		if seat.has(key):
			_short("%s.%s" % [at, key], seat[key], r.limit("kind_letters", 24) if key == "kind" else r.limit("role_letters", 300))
	if seat.has("about"):
		var about: Array = seat.about if seat.about is Array else [seat.about]
		if about.is_empty() or about.size() > r.limit("paragraphs", 6):
			_say("error", at + ".about", "This is a text, or a list of 1 to %d texts." % r.limit("paragraphs", 6))
		for text in about.slice(0, 20):
			_text(at + ".about", text)
	if seat.has("person"):
		_known(at + ".person", seat.person, _people, "person")
	if seat.has("picture"):
		_picture(at, seat.picture)
	if seat.has("join_late"):
		_not_yet(at + ".join_late", w.parts.seats.fields.join_late, "join_late")
	if not seat.has("choices"):
		return
	var choices := _dict(seat, "choices", at + ".choices")
	if choices.size() > r.limit("choices_in_role", 3):
		_say("error", at + ".choices", "A role has at most %d choices." % r.limit("choices_in_role", 3))
		return
	for n in choices:
		_choice("%s.choices.%s" % [at, str(n).left(60)], n, _entry(choices, n, "%s.choices.%s" % [at, str(n).left(60)]))


func _choice(at: String, n, choice: Dictionary) -> void:
	if not r.is_name(n):
		_say("error", at, "\"%s\" isn't a name. Names are small letters, digits and _, and begin with a letter." % str(n).left(60))
	_unknown(at, choice, ["name", "value", "of"])
	_short(at + ".name", choice.get("name"), r.limit("name_letters", 48))
	var of := _dict(choice, "of", at + ".of")
	if of.size() < 2 or of.size() > r.limit("answers_in_choice", 6):
		_say("error", at + ".of", "A choice has between 2 and %d answers, inside { }." % r.limit("answers_in_choice", 6))
	for word in of:
		var answer := _entry(of, word, "%s.of.%s" % [at, str(word).left(60)])
		_unknown("%s.of.%s" % [at, str(word).left(60)], answer, ["name", "about"])
		_short("%s.of.%s.name" % [at, str(word).left(60)], answer.get("name"), r.limit("name_letters", 48))
		if answer.has("about"):
			_short("%s.of.%s.about" % [at, str(word).left(60)], answer.about, r.limit("role_letters", 300))
	if not _known(at + ".value", choice.get("value"), _part("values"), "value"):
		return
	var value: String = choice.value
	if _choices.has(value):
		_say("error", at + ".value", "\"%s\" is picked in another choice already. Each choice needs a value of its own." % value)
	_choices[value] = of
	var words = _entry(_part("values"), value).get("of")
	if not _is(_entry(_part("values"), value).get("type"), "word"):
		_say("error", at + ".value", "\"%s\" isn't a value of the type \"word\", so no answer fits into it." % value)
	elif words is Array and (words.size() != of.size() or not words.all(func(x): return x is String and of.has(x))):
		_say("error", at + ".of", "The answers have to be the same words as in \"of\" of the value \"%s\"." % value)
	if not _part("groups").values().any(func(g): return g is Dictionary and g.get("with") is Dictionary and g["with"].has(value)) \
			and not _events_as_text().contains(value):
		_say("warning", at, "No group and no event asks for \"%s\", so it makes no difference what is picked." % value)


# Made once, because every choice looks into it.
func _events_as_text() -> String:
	if not _joined.has("as text"):
		_joined["as text"] = JSON.stringify([_part("events"), _part("own_steps")])
	return _joined["as text"]


## A group that is only there if something was picked. Says so where others count on it.
func _with(at: String, g: Dictionary) -> void:
	if not g["with"] is Dictionary or g["with"].is_empty():
		_say("error", at + ".with", "This says what has to be picked, as in { \"brings\": \"medic\" }.")
		return
	for value in g["with"]:
		if not _known("%s.with" % at, value, _choices, "value that a role lets its player pick"):
			continue
		var words: Array = g["with"][value] if g["with"][value] is Array else [g["with"][value]]
		if words.is_empty():
			_say("error", "%s.with.%s" % [at, value], "This is one of the answers, or a list of them.")
		for word in words:
			_known("%s.with.%s" % [at, value], word, _choices[value], "answer")


func _may_be_left_out(n) -> bool:
	return n is String and _entry(_part("groups"), n).has("with")


## A text for a small space. Every language has to fit.
func _short(at: String, value, most: int) -> void:
	_text(at, value)
	if not value is String:
		return
	var all: Array = r.texts.values().map(func(t): return t.get(value.substr(1), "")) if value.begins_with("@") else [value]
	for text in all:
		if text is String and text.length() > most:
			_say("error", at, "This text has %d letters, at most %d fit here." % [text.length(), most])
			return


func _picture(at: String, value) -> void:
	if not value in r.absent and not r.has_file(value, "png"):
		_say("error", at + ".picture", "There is no picture %s in this pack." % JSON.stringify(value).left(80), "", _may_be_missing(value, ["png"]))


## Several groups under one name, for conditions and for steps that go through them.
func _lists() -> void:
	var lists := _part("lists")
	for n in lists:
		var at := "lists.%s" % n
		if not r.is_name(n):
			_say("error", "lists", "\"%s\" isn't a name. Names are small letters, digits and _, and begin with a letter." % str(n).left(60))
		for part in [["groups", "group"], ["sides", "side"], ["seats", "seat"]]:
			if _part(part[0]).has(n):
				_say("error", at, "There is a %s called \"%s\" too. Give the list another name." % [part[1], n])
		if _people.has(n):
			_say("error", at, "There is a person called \"%s\" too. Give the list another name." % n)
		var list := _list(lists[n], at)
		if lists[n] is Array and (list.is_empty() or list.size() > r.limit("groups_in_list", 40)):
			_say("error", at, "This is a list of 1 to %d groups." % r.limit("groups_in_list", 40))
		for i in mini(list.size(), r.limit("groups_in_list", 40)):          # more is a mistake already
			if _known("%s[%d]" % [at, i], list[i], _part("groups"), "group") and list.find(list[i]) < i:
				_say("error", "%s[%d]" % [at, i], "\"%s\" is in this list twice." % list[i])


## The groups of a list, or nothing if this isn't the name of one.
func _in_list(value) -> Array:
	var list = _part("lists").get(value) if value is String else null
	if not list is Array or list.size() > r.limit("groups_in_list", 40):          # a longer one is a mistake of its own
		return []
	return list.filter(func(n): return n is String and _part("groups").has(n))


func _places() -> void:
	for n in _part("places"):
		var at := "places.%s" % n
		var p := _entry(_part("places"), n)
		if p.has("name"):          # only the editor shows it
			if p.name is String and p.name.begins_with("@"):
				_text(at + ".name", p.name)
				_say("note", at + ".name", "Players never see this name, only the text of a \"mark\".")
			else:
				_letters(at + ".name", p.name)
		var kinds := p.keys().filter(func(k): return k in ["at", "path", "around", "seen_by"])
		if kinds.size() > 1:
			_say("error", at, "A place has only one of \"%s\" and \"%s\"." % [kinds[0], kinds[1]])
		if p.has("around") or p.has("seen_by"):
			_moving_place(at, p)
		elif p.has("path"):
			var path := _list(p.path, at + ".path")
			if path.size() < 2 or path.size() > r.limit("path_points", 100):
				_say("error", at, "A path has between 2 and %d points." % r.limit("path_points", 100))
			for point in path:
				_point(at + ".path", point)
		elif p.has("at"):
			_point(at, p.at)
			_radius(at, p)
		else:
			_say("error", at, "A place needs \"at\", or \"path\" for a route.")


func _radius(at: String, p: Dictionary) -> void:
	var radius = p.get("radius", 30)
	if not _is_number(radius) or radius < 1 or radius > 5000:
		_say("error", at + ".radius", "The radius is a number of metres from 1 to 5000.")


## A place that goes where somebody goes, or where somebody last saw an enemy.
func _moving_place(at: String, p: Dictionary) -> void:
	_radius(at, p)
	var who = p.get("around", p.get("seen_by"))
	if p.has("around"):
		if not _known(at + ".around", who, _names_of(["groups", "people"]), "group or person"):
			return
		if _part("groups").has(who) and _people.has(who):
			_say("error", at + ".around", "\"%s\" is the name of a person and of a group. Give one of them another name." % who)
	elif not _known(at + ".seen_by", who, _part("groups"), "group"):
		return
	_somebody[at] = who


func _moves(place) -> bool:
	var p := _entry(_part("places"), place) if place is String and _part("places").has(place) else {}
	return p.has("around") or p.has("seen_by")


## What needs the whole scenario: who is on the field at some time, and how many are watched.
func _on_the_field() -> void:
	var soldiers := 0
	for n in _part("groups"):
		var leaders := []
		for p in _list(_entry(_part("groups"), n).get("people", []), "groups.%s.people" % n):
			if p is String and _people.has(p):
				_group_people[p] = n
				soldiers += 1
				if _is(_entry(_people, p).get("leader"), true):
					leaders.append(p)
		if leaders.size() > 1:
			_say("error", "groups.%s.people" % n, "\"%s\" and \"%s\" are both \"leader\". A group has one." % [leaders[0], leaders[1]])
	if soldiers > r.limit("people_on_field", 40):
		_say("error", "groups", "There are %d people with a name in the groups, at most %d." % [soldiers, r.limit("people_on_field", 40)])
	for at in _somebody:
		_never_there(at, _somebody[at])
	var watching := {}
	for who in _noticing:
		for n in _part("groups"):
			if who == n or _is(_entry(_part("groups"), n).get("side"), who):
				watching[n] = true
		if _people.has(who):
			watching[who] = true
	if watching.size() > r.limit("watched_groups", 60):
		_say("error", "events", "\"notices\" is asked about %d groups and people, at most %d. Ask about fewer, not about a whole side." % [watching.size(), r.limit("watched_groups", 60)])


## What hangs on a group or person who never comes onto the field.
func _never_there(at: String, who: String) -> void:
	if _part("groups").has(who):
		if _is(_entry(_part("groups"), who).get("waits"), true) and not _seen.has("send:" + who):
			_say("warning", at, "\"%s\" waits, and no event ever sends it, so nothing comes of this." % who)
	elif _people.has(who) and not _group_people.has(who):
		_say("warning", at, "\"%s\" is in no group, so nothing comes of this." % who)


func _values(values: Dictionary, part: String) -> void:
	for n in values:
		var at := "%s.%s" % [part, n]
		if not r.is_name(n):
			_say("error", at, "\"%s\" isn't a name." % str(n).left(60))
		if _is(n, "difficulty"):
			_say("error", at, "This name is taken: \"difficulty\" is the level that the player has picked. Every scenario has it. Give yours another name.")
		var v := _entry(values, n, at)
		match v.get("type"):
			"switch":
				if not v.get("start", false) is bool:
					_say("error", at, "A switch starts with true or false.")
			"number":
				for key in ["start", "least", "most"]:
					if v.has(key) and not _is_number(v[key]):
						_say("error", at, "\"%s\" has to be a number." % key)
						return
				if v.get("least", -1e9) > v.get("most", 1e9) or v.get("start", 0) < v.get("least", -1e9) or v.get("start", 0) > v.get("most", 1e9):
					_say("error", at, "The start has to lie between \"least\" and \"most\".")
			"word":
				var of := _list(v.get("of"), at + ".of")
				if of.any(func(x): return x is String and (x.begins_with("=") or x.begins_with("$"))):
					_say("error", at, "A word can't begin with = or $.")
				if of.is_empty() or not v.get("start") in of or of.any(func(x): return not x is String):
					_say("error", at, "A word needs \"of\", the list of words it can be, and one of them as \"start\".")
			_:
				_known(at + ".type", v.get("type"), {"switch": 1, "number": 1, "word": 1}, "type of value")


func _endings() -> void:
	for n in _part("endings"):
		var at := "endings.%s" % n
		var e := _entry(_part("endings"), n)
		if n in ["won", "lost"]:
			if not _is(e.get("result", n), n):
				_say("error", at, "\"%s\" can't have another result." % n)
		else:
			_known(at + ".result", e.get("result"), {"won": 1, "lost": 1}, "result")
		if e.has("side"):
			_for_players(at + ".side", e.side)
		for key in ["title", "text"]:
			if e.has(key):
				_text("%s.%s" % [at, key], e[key])
		if e.has("voice"):
			_voice(at + ".voice", e.voice)
			if not e.has("text"):
				_say("warning", at, "Somebody speaks here, but there is no \"text\" to read for those who play without sound.")
	if _s.has("ends_by"):
		_known("ends_by", _s.ends_by, {"goals": 1, "events": 1}, "way to end")
	if _s.has("wiped_out"):
		_known("wiped_out", _s.wiped_out, {"lost": 1, "goes_on": 1}, "choice")


## An `end` step. Between several sides it has to be clear who has won.
func _whose_ending(at: String, step: Dictionary, ending: String) -> void:
	var about := _entry(_part("endings"), ending) if _part("endings").has(ending) else {}
	if step.get("side") is String and not step.side.begins_with("$") and _part("sides").has(step.side):
		_for_players(at + ".side", step.side)
	elif _against() and not step.has("side") and not about.has("side") and _is(about.get("result", ending), "won"):
		_say("error", at, "Players lead several sides here, so say who has won: %s." % _one_of_led())


func _stages() -> void:
	var stages := _list(_s.get("stages", []), "stages")
	if stages.size() > r.limit("stages", 100):
		_say("error", "stages", "There are %d stages, at most %d." % [stages.size(), r.limit("stages", 100)])
	for n in stages.slice(0, r.limit("stages", 100)):
		if not r.is_name(n):
			_say("error", "stages", "%s isn't a name." % JSON.stringify(n).left(60))


func _posts() -> void:
	var posts := _part("posts")
	for n in posts:
		var at := "posts.%s" % n
		var p := _entry(posts, n)
		if p.has("name"):
			_text(at + ".name", p.name)
		_known(at + ".side", p.get("side"), _part("sides"), "side")
		var people := _list(p.get("held_by"), at + ".held_by")
		if people.is_empty() or people.size() > r.limit("people_in_post", 6):
			_say("error", at + ".held_by", "Between 1 and %d people can hold a post, one after the other." % r.limit("people_in_post", 6))
		for i in mini(people.size(), r.limit("people_in_post", 6)):
			var spot := "%s.held_by[%d]" % [at, i]
			if not _known(spot, people[i], _people, "person"):
				continue
			if people.find(people[i]) < i:
				_say("error", spot, "\"%s\" is in this list twice." % people[i])
			if not _is(_entry(_people, people[i]).get("soldier"), true):
				_say("error", spot, "\"%s\" isn't a soldier. Add \"soldier\": true to the person." % people[i])
			if _side_of(p.get("side")) != "" and _side_of(people[i]) != "" and _side_of(people[i]) != p.side:
				_say("warning", spot, "\"%s\" belongs to another side." % people[i])
			_somebody[spot] = people[i]
		if p.has("takes"):
			_a_time(at + ".takes", p.takes)
		if p.has("leads"):
			_kind(at + ".leads", "groups", p.leads)
		if p.has("while_vacant"):
			_kind(at + ".while_vacant", "go_on|hold", p.while_vacant)


func _goals() -> void:
	var goals := _part("goals")
	for n in goals:
		var at := "goals.%s" % n
		var g := _entry(goals, n)
		_text(at, g.get("text"))
		if g.has("heard_by"):
			_heard_by(at, g.heard_by)
		if g.has("optional"):
			_yes_no(at + ".optional", g.optional)
		if g.has("waits"):
			_yes_no(at + ".waits", g.waits)
		if g.has("once_open"):
			_yes_no(at + ".once_open", g.once_open)
			if _is(g.once_open, true) and (_is(g.get("optional"), true) or not _is(g.get("waits"), true) and not g.has("after")):
				_say("remark", at + ".once_open", "This changes nothing: `once_open` is for a goal that counts and that a step opens (`\"waits\": true`).")
		if g.has("after"):
			_known(at + ".after", g.after, goals, "goal")
		if _known(at + ".do", g.get("do"), w.goals, "kind of goal"):
			_fields(at, g, w.goals[g.do], ["do", "text", "optional", "after", "waits", "once_open", "heard_by", "side"], "goal")
		if g.has("side"):
			_for_players(at + ".side", g.side)
		elif _against():
			_say("error", at, "Players lead several sides here, so say whose goal this is: %s." % _one_of_led())
		if _may_be_left_out(g.get("group")):
			_say("warning", at, "\"%s\" may be missing, because it depends on what a player picks. Then nobody can do this goal." % g.group)
		if _is(g.get("do"), "reach") and not g.has("after") and not _is(g.get("waits"), true):
			var there := _already_in(g.get("place"), g.get("group"), g.get("side"))
			if there != "":
				_say("warning", at, "\"%s\" is already in this place when the battle begins, so the goal is done at once." % there)
		var seen := {n: true}
		var step = g.get("after")
		while step is String and goals.has(step):
			if seen.has(step):
				_say("error", at, "This goal waits for itself, so it can never begin.")
				break
			seen[step] = true
			step = _entry(goals, step).get("after")


## A group that stands in a place from the start: the one asked for, or any of the goal's side.
func _already_in(place, group, side) -> String:
	var p := _entry(_part("places"), place)
	if not _is_point(p.get("at")) or not _is_number(p.get("radius", 30)):
		return ""
	for n in _part("groups"):
		var g := _entry(_part("groups"), n)
		if group != null and not _is(n, group) or _is(g.get("waits"), true):
			continue
		if group == null and not (_is(g.get("side"), side) if side is String else g.get("side") in _led):
			continue
		var from = _entry(_part("groups"), g.rides).get("at") if g.has("rides") else g.get("at")
		var start := {"at": from} if from is Array else _entry(_part("places"), from)
		var at = start.path[0] if start.get("path") is Array and not start.path.is_empty() else start.get("at")
		if _is_point(at) and Vector2(at[0], at[1]).distance_to(Vector2(p.at[0], p.at[1])) <= p.get("radius", 30):
			return n
	return ""


func _groups() -> void:
	var groups := _part("groups")
	var men := 0
	var where := {}
	var by_choice := {}
	for n in groups:
		var at := "groups.%s" % n
		var g := _entry(groups, n)
		_known(at + ".side", g.get("side"), _part("sides"), "side")
		if g.has("name"):
			_text(at + ".name", g.name)
		if g.has("rides"):
			_known(at + ".rides", g.rides, groups, "group")
			if g.rides is String and groups.has(g.rides) and (g.rides == n or not _has_vehicle(_entry(groups, g.rides))):
				_say("error", at + ".rides", "\"%s\" has no vehicle to ride in." % g.rides)
			if _may_be_left_out(g.rides) and not _is(groups[g.rides]["with"], g.get("with")):
				_say("error", at + ".rides", "\"%s\" may be missing, because it depends on what a player picks. Give this group the same \"with\"." % g.rides)
		elif g.get("at") is Array:
			_point(at + ".at", g.at)
		else:
			if _known(at + ".at", g.get("at"), _part("places"), "place") and _moves(g.at):
				_say("error", at + ".at", "\"%s\" is a place that moves, so nobody can start there." % g.at)
		if g.has("facing") and (not _is_number(g.facing) or absf(g.facing) > 360):
			_say("error", at + ".facing", "This is a number of degrees, from 0 to 360.")
		var units := _list(g.get("units"), at + ".units")
		var own: int = r.own_men(g, _people).size()
		if (units.is_empty() and own == 0) or units.size() > r.limit("units_in_group", 40):
			_say("error", at + ".units", "A group has between 1 and %d units." % r.limit("units_in_group", 40))
			units = units.slice(0, r.limit("units_in_group", 40))
		var before := men
		for u in units:
			men += _unit(at + ".units", u)
		if g.get("people") is Array and not (units.is_empty() and own == 0) and g.people.size() - own > men - before and not _has_vehicle(g):
			_say("warning", at + ".people", "There are more people (%d) than men in this group (%d)." % [g.people.size() - own, men - before])
		men += own
		if g.has("with"):
			_with(at, g)
		for p in _list(g.get("people", []), at + ".people").slice(0, r.limit("people_on_field", 40) + 1):      # more are refused below
			if _known(at + ".people", p, _people, "person"):
				var who := _entry(_people, p)
				if not _is(who.get("soldier"), true):
					_say("error", at + ".people", "\"%s\" isn't a soldier. Add \"soldier\": true to the person." % p)
				if who.has("class") and not _part("people").has(p):
					_class(at + ".people", who["class"])         # what it names can be another thing in this scenario
				if where.has(p):
					_say("error", at + ".people", "\"%s\" is already in the group \"%s\"." % [p, where[p]])
				if who.has("side") and not _is(who.side, g.get("side")):
					_say("warning", at + ".people", "\"%s\" belongs to another side." % p)
				if not who.has("class") and _is(who.get("soldier"), true) and men - own == before + units.size() and _has_vehicle(g) and units.all(func(u): return _has_vehicle({"units": [u]})):
					_say("warning", at + ".people", "This group has only vehicles, so no man in it becomes \"%s\". Put them into a group with men, or give them a \"class\"." % p)
				where[p] = n
		if g.has("seat") and _known(at + ".seat", g.seat, _part("seats"), "seat") and not _is(_entry(_part("seats"), g.seat).get("side"), g.get("side")):
			_say("error", at + ".seat", "This seat is on another side.")
		if g.has("owner"):
			_known(at + ".owner", g.owner, w.owners, "owner")
			if g.owner is String and g.owner == "player" and not g.has("seat") and not _any_player_leads(g):
				_say("error", at + ".owner", "To belong to a player, the group needs a \"seat\", or \"players\": true on a side that players lead.")
		if g.has("players"):
			_yes_no(at + ".players", g.players)
			if not _is(_entry(_part("sides"), g.get("side")).get("led_by"), "players"):
				_say("warning", at + ".players", "Nobody plays on this side, so this changes nothing.")
		if g.has("prisoner"):
			_yes_no(at + ".prisoner", g.prisoner)
			if _is(g.prisoner, true) and not _is(g.get("owner"), "frozen"):
				_say("warning", at + ".prisoner", "This changes nothing: only a group with \"owner\": \"frozen\" can stand there as prisoners.")
			elif _is(g.prisoner, true) and (g.has("rides") or _has_vehicle(g)):
				_say("warning", at + ".prisoner", "Prisoners stand on the ground. A vehicle, and whoever sits in one, only stands still.")
		if g.has("order"):
			_order(at + ".order", _entry(g, "order", at + ".order"), ["do"], n)
		if g.has("waits"):
			_yes_no(at + ".waits", g.waits)
			if g.waits is bool and g.waits and not _seen.has("send:" + n):
				_say("warning", at, "This group waits, but no event ever sends it.")
		if _seen.has("first:" + n) and not _is(g.get("waits"), true):
			_say("error", at, "An event sends this group, but it is there from the start. Add \"waits\": true.")
		if g.has("with"):
			men = before + _add_choice(by_choice, g, men - before)
	for value in by_choice:
		men += by_choice[value].values().max()
	for key in _seen:
		var parts: PackedStringArray = key.split(":")
		# Another step may open it to the players first.
		if parts[0] == "handed" and groups.has(parts[1]) and not (_seen.has("opened:" + parts[1]) and _is(_entry(_part("sides"), _entry(groups, parts[1]).get("side")).get("led_by"), "players")):
			_say("error", _seen[key], "\"%s\" has no \"seat\", so it can't be handed to a player." % parts[1])
		if parts[0] == "ordered?" and groups.has(parts[1]) and not _entry(groups, parts[1]).has("order") and not _seen.has("order:" + parts[1]):
			_say("warning", _seen[key], "\"%s\" never gets an order, so this never becomes true." % parts[1])
	for n in groups:
		var g := _entry(groups, n)
		var holds := at_first(g) if not _seen.has("hold:" + n) else str(_seen["hold:" + n])
		if holds != "" and _ai_leads(g) and not _seen.has("owner:" + n):
			_say("warning", holds if holds != "order" else "groups.%s.order" % n, "The game's AI leads \"%s\", so it goes there in its own way and may leave again. To stay, it needs the \"owner\" \"story\"." % n)
	if men > r.limit("men", 600):
		_say("error", "groups", "There are about %d men and vehicles, at most %d." % [men, r.limit("men", 600)])
	for p in _people:
		var who := _entry(_people, p)
		if _seen.has("dead?" + p) and not where.has(p):
			_say("warning", _seen["dead?" + p], "\"%s\" isn't in any group here, so this never becomes true." % p)
		var lives: bool = (_is(who.get("protected"), "full") or _is(who.get("protected"), "wounded_only")) and not _seen.has("protect:" + p)
		if where.has(p) and _seen.has("speaks:" + p) and not who.has("if_dead") and not lives and not _lost_without(p):
			_say("warning", _seen["speaks:" + p], "\"%s\" may be dead by then. Say who speaks instead with \"if_dead\"; as it is, the line is left out." % p)


## Unit types of the pack, or of the scenario `s`, which can also build on those of the pack.
func _unit_types(own: Dictionary, s: Dictionary) -> void:
	var about: Dictionary = w.unit_types
	var known: Array = TYPE + about.fields.keys()
	var ready: Dictionary = r.unit_types(s)
	var all: Dictionary = r.pack.unit_types.duplicate() if r.pack.get("unit_types") is Dictionary else {}
	all.merge(own, true)
	if all.size() > r.limit("unit_types", 60):
		_say("error", "unit_types", "There are %d unit types, at most %d." % [all.size(), r.limit("unit_types", 60)])
		return
	for n in own:
		var at := "unit_types.%s" % str(n).left(60)
		if not r.is_name(n):
			_say("error", at, "\"%s\" isn't a name. Names are small letters, digits and _, and begin with a letter." % str(n).left(60))
			continue
		if w.units.has(n):
			_say("error", at, "The unit \"%s\" comes with the Box. Give yours another name." % n)
			continue
		var t := _entry(own, n, at)
		_unknown(at, t, known)
		if t.has("about"):
			_text(at + ".about", t.about)
		if t.has("name"):
			_text(at + ".name", t.name)
		elif not _named_above(t, all):
			_say("error", at + ".name", "Text is missing here.")
		if not _known(at + ".from", t.get("from"), _both_of(w.units, all), "unit"):
			continue
		if not ready.has(n):
			_say("error", at + ".from", "This doesn't lead to a unit of the Box. Either it goes in a circle, or there are more than %d steps, or a unit on the way has a mistake." % about.deep)
			continue
		for f in about.fields:
			if t.has(f):
				_type_field("%s.%s" % [at, f], t[f], f, ready[n])
		if t.has("rockets") and not _has_launcher(ready[n]):
			_say("warning", at + ".rockets", "Nobody in this unit has a launcher, so this does nothing.")


# Of the groups for different answers only the largest can come. A group that needs several choices counts under its first
# one, which is never too few. Gives what counts at once: nothing, or all men if the choice isn't known.
func _add_choice(by_choice: Dictionary, g: Dictionary, count: int) -> int:
	var value = g["with"].keys()[0] if g["with"] is Dictionary and not g["with"].is_empty() else null
	if not _choices.has(value) or _choices[value].is_empty():
		return count
	if not by_choice.has(value):
		by_choice[value] = {}
		for word in _choices[value]:
			by_choice[value][word] = 0
	for word in (g["with"][value] if g["with"][value] is Array else [g["with"][value]]):
		if by_choice[value].has(word):
			by_choice[value][word] += count
	return 0


func _named_above(t: Dictionary, all: Dictionary) -> bool:
	for i in int(w.unit_types.deep):
		t = _entry(all, t.get("from"))
		if t.has("name"):
			return true
	return false


func _type_field(at: String, value, field: String, type: Dictionary) -> void:
	var f: Dictionary = w.unit_types.fields[field]
	if not ("vehicles" if type.vehicle else "men") in f["for"]:
		_say("error", at, "Only %s can have this." % ("men" if type.vehicle else "vehicles"))
		return
	match f.type:
		"percent", "number":
			if not _is_number(value) or value < f.least or value > f.most or (f.type == "number" and not _is_whole(value)):
				_say("error", at, "This has to be a %s from %d to %d.%s" % ["number" if f.type == "percent" else "whole number", f.least, f.most,
					" It is a percentage: 100 is the normal unit." if f.type == "percent" else ""])
		"skill":
			_known(at, value, w.skills, "skill")
		"yes_no":
			_yes_no(at, value)
		"mark":
			_known(at, value, _as_set(w.unit_types.marks), "mark")
		"model":
			if _known(at, value, w.unit_types.models, "vehicle") and w.unit_types.models[value] != type.unit:
				_say("error", at, "This vehicle is made from \"%s\", so \"from\" has to lead there." % w.unit_types.models[value])
		"roles":
			var men := 0
			var good := value is Array
			for role in _list(value, at):
				if not _known(at, role, w.unit_types.roles, "role"):
					good = false
				else:
					men += int(w.unit_types.roles[role].men)
			if good and (men < 1 or men > r.limit("men_in_type", 12)):
				_say("error", at, "A unit has between 1 and %d men, and these are %d." % [r.limit("men_in_type", 12), men])


func _has_launcher(type: Dictionary) -> bool:
	if not type.has("roles"):
		return type.unit == "at"
	return type.roles is Array and type.roles.any(func(role): return role is String and w.unit_types.roles.get(role, {}).get("launcher", false))


func _unit(at: String, u) -> int:
	if not u is String:
		_say("error", at, "A unit is written as \"rifles\" or \"rifles:6\".")
		return 0
	var kind: String = u.get_slice(":", 0)
	if not _known(at, kind, _units, "unit"):
		return 0
	var unit: Dictionary = _units[kind]
	if u.contains(":"):
		var count: String = u.get_slice(":", 1)
		if unit.get("vehicle", false):
			_say("error", at, "\"%s\": a vehicle has no number of men. Write it several times for several vehicles." % u)
		elif not count.is_valid_int() or int(count) < 1 or int(count) > 40 or u.count(":") > 1:
			_say("error", at, "\"%s\": the number of men is from 1 to 40." % u)
		else:
			return int(count)
	return int(unit.get("men", 1))


func _has_vehicle(g: Dictionary) -> bool:
	return g.get("units") is Array and g.units.any(func(u): return u is String and _units.get(u, {}).get("vehicle", false))


func _talk(at: String, t: Dictionary) -> void:
	if t.has("kind"):
		_known(at + ".kind", t.kind, _as_set(KINDS_OF_TALK), "kind of talk")
	if t.has("heard_by"):
		_heard_by(at + ".heard_by", t.heard_by)
	elif t.has("lines"):
		_seen_by_both(at, t, "heard_by")
	var lines := _list(t.get("lines", []), at + ".lines")
	if lines.is_empty() and not t.has("then_ask"):
		_say("error", at, "Nobody says anything here.")
	if lines.size() > r.limit("lines_in_talk", 100):
		_say("error", at, "A talk has at most %d lines." % r.limit("lines_in_talk", 100))
	for i in lines.size():
		_line("%s.lines[%d]" % [at, i], lines[i])
	_labels(at, t)
	if not t.has("then_ask"):
		return
	at += ".then_ask"
	var ask := _entry(t, "then_ask", at)
	_unknown(at, ask, ["text", "within", "asked", "choices"])
	_text(at, ask.get("text"))
	_a_time(at + ".within", ask.get("within"))
	if ask.has("asked") and _known(at + ".asked", ask.asked, _names_of(["sides", "seats"]), "side or seat"):
		if _part("sides").has(ask.asked) and not _is(_entry(_part("sides"), ask.asked).get("led_by"), "players"):
			_say("error", at + ".asked", "No player is on this side.")
	elif not ask.has("asked") and _against():
		_say("error", at, "Players lead several sides here, so say who is asked, with \"asked\".")
	var choices := _list(ask.get("choices"), at + ".choices")
	if choices.size() < 2 or choices.size() > r.limit("choices", 4):
		_say("error", at, "There are between 2 and %d choices." % r.limit("choices", 4))
	var otherwise := 0
	for i in choices.size():
		var c := _as_entry(choices[i], "%s.choices[%d]" % [at, i])
		_unknown("%s.choices[%d]" % [at, i], c, ["say", "set", "otherwise"])
		_text("%s.choices[%d]" % [at, i], c.get("say"))
		if c.has("otherwise"):
			_yes_no(at, c.otherwise)
			otherwise += int(c.otherwise is bool and c.otherwise)
		for v in _dict(c, "set", at):
			if _is(v, "difficulty"):
				_say("error", at, ONLY_PICKED)
			elif _known("%s.choices[%d].set" % [at, i], v, _all_values(), "value"):
				if _is_sum(c["set"][v]) or c["set"][v] is String and c["set"][v].begins_with("$"):
					_say("error", at, "An answer sets \"%s\" to something fixed, not to a sum or a blank. Set a switch here, and let an event do the rest." % v)
				else:
					_fits(at, v, c["set"][v])
				_seen["set:" + v] = at
	if otherwise != 1:
		_say("error", at, "Exactly one choice needs \"otherwise\": true, for when nobody answers.")


func _line(at: String, line) -> void:
	line = _as_entry(line, at)
	_unknown(at, line, LINE)
	if _known(at + ".who", line.get("who"), _people, "person"):
		_seen["speaks:" + line.who] = at
	_text(at + ".say", line.get("say"))
	if line.has("by"):
		_known(at + ".by", line.by, _as_set(HOW), "way to speak")
	if line.has("look"):
		_known(at + ".look", line.look, _part("places"), "place")
	if line.has("voice"):
		_voice(at + ".voice", line.voice)
	_talking(at, line)


## How lines are heard, in the scenario, a person or a line.
func _talking(at: String, entry: Dictionary) -> void:
	if entry.has("talking"):
		_known(at + ".talking" if at != "" else "talking", entry.talking, w.talkings, "way to talk")


## A recording of somebody who speaks. The line stays as long as it lasts, so it can't be endless.
func _voice(at: String, file) -> void:
	_sound(at, file)
	var most: int = r.limit("voice_seconds", 180)
	if file is String and r.sound_seconds(file) > most:
		_say("error", at, "This recording is %d seconds long, at most %d. Cut it into several lines." % [r.sound_seconds(file), most])


# Whatever has the plain name of a sound or picture may be missing. Anything else is a mistake that nothing after us expects.
static func _may_be_missing(file, endings: Array) -> bool:
	return file is String and file.begins_with("media/") and not ".." in file and file.get_extension() in endings


func _sound(at: String, file) -> void:
	if file in r.absent:
		return
	if not file is String or not file.get_extension() in r.SOUNDS or not r.files.has(file):
		_say("error", at, "There is no sound file %s in this pack." % JSON.stringify(file).left(80), _near(file, r.files.keys()) if file is String else "",
			_may_be_missing(file, r.SOUNDS))
	elif r.whole_seconds(file) <= 0.0:
		_say("error", at, "This isn't an Ogg Vorbis sound." if file.get_extension() == "ogg" else "This isn't an .%s sound." % file.get_extension(), "", true)
	elif r.with_pieces:
		# Reads the whole file, so only for the maker. A player hears nothing of a file that isn't fit, and the text is there.
		var why: String = _media.why_no_sound(r.bytes(file), file.get_extension())
		if why != "":
			_say("error", at, why, "", true)


# How a sound is trimmed and evened out. What is wrong here is left out when it plays, so these are only warnings, and only makers
# get them.
func _clips() -> void:
	var all = r.pack.clips
	if not all is Dictionary:
		_say("warning", "clips", "This has to be a list of sounds with entries: { \"media/a.ogg\": { \"gain\": 3 } }.")
		return
	for file in all:
		var at := "clips.%s" % str(file).left(80)
		var c = all[file]
		if not c is Dictionary:
			_say("warning", at, "This has to be an entry with \"gain\", \"from\" and \"to\".")
			continue
		if not file.get_extension() in r.SOUNDS or not r.files.has(file):
			_say("warning", at, "There is no sound file %s in this pack." % JSON.stringify(file).left(80), _near(file, r.files.keys()))
			continue
		for key in c:
			if not key in ["gain", "from", "to"]:
				_say("warning", at, "Nobody knows \"%s\" here. There are \"gain\", \"from\" and \"to\"." % str(key).left(40))
		if c.has("gain") and (not _is_number(c.gain) or c.gain < r.LEAST_GAIN or c.gain > r.MOST_GAIN):
			_say("warning", at + ".gain", "This is a number from %d to %d, in decibels." % [r.LEAST_GAIN, r.MOST_GAIN])
		var kept: Dictionary = r.clip(file)
		if c.has("from") and not kept.has("from") or c.has("to") and not kept.has("to"):
			_say("warning", at, "\"from\" and \"to\" are seconds inside of the sound, which is %.2f long, with at least 0.1 between them. All of it plays now." % r.whole_seconds(file))


func _music() -> void:
	var all := _part("music")
	var moments := {}
	for n in all:
		var at := "music.%s" % n
		var e := _entry(all, n)
		if n == "none":
			_say("error", at, "\"none\" means silence. Give this another name.")
		if n == "radio":
			_say("error", at, "\"radio\" means the player's own radio. Give this another name.")
		_tracks(at, e)
		var about: Dictionary = w.parts.music.fields
		if e.has("loudness") and (not _is_number(e.loudness) or e.loudness < about.loudness.least or e.loudness > about.loudness.most):
			_say("error", at + ".loudness", "This is a number from %d to %d." % [about.loudness.least, about.loudness.most])
		if e.has("once"):
			_yes_no(at + ".once", e.once)
		for moment in (e["for"] if e.get("for") is Array else [e["for"]]) if e.has("for") else []:
			if not _known(at + ".for", moment, _names_of(["briefing or battle", "won or lost", "endings"]), "moment"):
				continue
			if moments.has(moment):
				_say("warning", at + ".for", "\"%s\" already plays then, so this isn't heard." % moments[moment])
			else:
				moments[moment] = n
		if not e.has("for") and not _seen.has("music:" + n):
			_say("warning", at, "Nothing ever plays this music.")


## What the mission wishes of the player's radio.
func _radio() -> void:
	if not _s.has("radio"):
		return
	if not _s.radio is Dictionary:
		_say("error", "radio", "This is { ... }, as in %s." % JSON.stringify(w.radio.example))
		return
	var e: Dictionary = _s.radio
	var all := _part("music")
	_unknown("radio", e, w.radio.fields.keys())
	for key in ["take_over", "hide_widget"]:
		if e.has(key):
			_yes_no("radio." + key, e[key])
	if e.has("station") and _known("radio.station", e.station, all, "music") and not _seen.has("music:" + e.station):
		_seen["music:" + e.station] = "radio.station"
	if e.has("name"):
		_text("radio.name", e.name)
		if e.name is String and not e.name.begins_with("@") and e.name.length() > w.radio.fields.name.most:
			_say("error", "radio.name", "This has more than %d letters." % w.radio.fields.name.most)
	var dial: Dictionary = w.radio.fields.dial
	if e.has("dial") and (not _is_number(e.dial) or e.dial < dial.least or e.dial > dial.most or not is_equal_approx(e.dial * 2.0, roundf(e.dial * 2.0))):
		_say("error", "radio.dial", "This is a number from %s to %s, in steps of 0.5." % [dial.least, dial.most])
	for key in ["name", "dial"]:
		if e.has(key) and not e.has("station"):
			_say("warning", "radio." + key, "Without \"station\" this does nothing.")
	if _is(e.get("take_over"), true) and all.is_empty():
		_say("warning", "radio.take_over", "The scenario has no music, so the player's radio would only fall silent.")
	if _is(e.get("take_over"), false):
		var played := all.keys().filter(func(n): return _entry(all, n).has("for") or _seen.get("music:" + str(n), "radio.station") != "radio.station")
		if not played.is_empty():
			_say("warning", "radio.take_over", "The scenario plays \"%s\", but doesn't ask to take over the player's radio. So nobody hears it there." % played[0])


# With `hear_from`, a role without a person hears from the camera.
func _who_hears() -> void:
	for n in _part("seats"):
		var seat := _entry(_part("seats"), n)
		var people := _part("groups").values().any(func(g): return g is Dictionary and _is(g.get("seat"), n) and g.get("people") is Array and not g.people.is_empty())
		if seat.has("side") and not seat.has("person") and not people:
			_say("warning", "seats.%s" % str(n).left(60), "Whoever has this role hears the battle from the camera, because no \"person\" belongs to it.")


## What is heard around: every entry of `sounds`.
func _sounds() -> void:
	var all := _part("sounds")
	var about: Dictionary = w.parts.sounds.fields
	for n in all:
		var at := "sounds.%s" % n
		var e := _entry(all, n)
		if n == "all":
			_say("error", at, "\"all\" means every sound. Give this another name.")
		var most: int = r.limit("files_in_sound", 12)
		if not e.has("files"):
			_sound(at + ".file", e.get("file"))
		elif e.has("file"):
			_say("error", at, "This has both \"file\" and \"files\". Take one of them away.")
		elif not e.files is Array or e.files.is_empty() or e.files.size() > most:
			_say("error", at + ".files", "This is a list of 1 to %d sound files." % most)
		else:
			for i in e.files.size():
				_sound("%s.files[%d]" % [at, i], e.files[i])
		if e.has("kind"):
			_known(at + ".kind", e.kind, w.sound_kinds.of, "kind of sound")
		elif e.has("vary"):
			_say("warning", at + ".vary", "Without a \"kind\" this does nothing.")
		for key in ["loudness", "reach", "vary", "carries"]:
			if e.has(key) and (not _is_number(e[key]) or e[key] < about[key].least or e[key] > about[key].most):
				_say("error", "%s.%s" % [at, key], "This is a number from %d to %d." % [about[key].least, about[key].most])
		for key in ["shuffle", "one"]:
			if e.has(key):
				_yes_no("%s.%s" % [at, key], e[key])
		var times: int = r.limit("sound_times", 100)
		if e.has("repeat") and not e.repeat is bool and not (_is_number(e.repeat) and e.repeat == floorf(e.repeat) and e.repeat >= 1 and e.repeat <= times):
			_say("error", at + ".repeat", "This is true, false or a whole number from 1 to %d." % times)
		for key in ["pause", "pause_up_to"]:
			if e.has(key):
				_a_time("%s.%s" % [at, key], e[key])
		if e.has("pause_up_to") and _is_time(e.pause_up_to) and _seconds(e.pause_up_to) < (_seconds(e.pause) if _is_time(e.get("pause")) else 0.0):
			_say("error", at + ".pause_up_to", "\"pause_up_to\" is shorter than \"pause\".")
		if e.has("at"):
			_kind(at + ".at", "place", e.at)
		for moment in (e["for"] if e.get("for") is Array else [e["for"]]) if e.has("for") else []:
			_known(at + ".for", moment, _names_of(["briefing or battle", "won or lost", "endings"]), "moment")
		if not e.has("for") and not _seen.has("sound:" + n):
			_say("warning", at, "Nothing ever plays this sound.")


## One file, or several that play one after the other.
func _tracks(at: String, e: Dictionary) -> void:
	var many := 1
	if not e.has("files"):
		_sound(at + ".file", e.get("file"))
	else:
		var files := _list(e.files, at + ".files")
		many = files.size()
		var most: int = r.limit("tracks", 20)
		if e.has("file"):
			_say("error", at, "Music has \"file\" or \"files\", not both.")
		if e.files is Array and (files.is_empty() or many > most):
			_say("error", at + ".files", "This is a list of 1 to %d sound files." % most)
		for i in mini(many, most):
			_sound("%s.files[%d]" % [at, i], files[i])
	if e.has("shuffle"):
		_yes_no(at + ".shuffle", e.shuffle)
		if many < 2:
			_say("warning", at + ".shuffle", "With one track there is nothing to shuffle.")
	for key in ["fade", "pause"]:
		if e.has(key) and _a_time("%s.%s" % [at, key], e[key]) and _seconds(e[key]) > r.limit("track_" + key, 20):
			_say("error", "%s.%s" % [at, key], "This is at most %d seconds." % r.limit("track_" + key, 20))
	if e.has("fade") and e.has("pause"):
		_say("warning", at, "With \"pause\" the tracks don't go over into each other, so \"fade\" does nothing here.")


func _briefing() -> void:
	var list := _list(_s.get("briefing", []), "briefing")
	for i in list.size():
		var at := "briefing[%d]" % i
		var b := _as_entry(list[i], at)
		if b.has("if"):
			_briefing_if(at + ".if", b["if"])
			b = b.duplicate()
			b.erase("if")
		if b.has("say"):
			_line(at, b)
		elif b.has("draw"):
			_unknown(at, b, ["draw", "from", "to", "at", "ink", "text"])
			_known(at + ".draw", b.draw, _as_set(["arrow", "circle", "cross"]), "drawing")
			for key in (["from", "to"] if b.draw is String and b.draw == "arrow" else ["at"]):
				if _known("%s.%s" % [at, key], b.get(key), _part("places"), "place") and _moves(b[key]):
					_say("error", "%s.%s" % [at, key], "\"%s\" is a place that moves. In the briefing it isn't anywhere yet." % b[key])
			if b.has("ink"):
				_known(at + ".ink", b.ink, w.inks, "ink")
			if b.has("text"):
				_text(at + ".text", b.text)
		else:
			_say("error", at, "An entry of the briefing has \"say\" or \"draw\".")


## An entry of the briefing that depends on one value, usually on what the campaign remembers or on the difficulty.
func _briefing_if(at: String, asked) -> void:
	if not asked is Dictionary:
		_say("error", at, "This is a question about one value, like { \"value\": \"bridge_blown\" }.")
		return
	_unknown(at, asked, ["value", "equals", "at_least", "at_most"])
	_known(at + ".value", asked.get("value"), _all_values(), "value")
	for k in ["at_least", "at_most"]:
		if asked.has(k) and not _is_number(asked[k]):
			_say("error", "%s.%s" % [at, k], "\"%s\" is a number." % k)


# --- Events and steps

func _own_steps() -> void:
	var own := _own
	var circles := _in_circles()
	for n in own:
		var at := "own_steps.%s" % n
		_ready_made = not _part("own_steps").has(n)
		var o := _entry(own, n)
		_labels(at, o)
		_blanks = _dict(o, "blanks", at + ".blanks").duplicate()
		if _blanks.size() > r.limit("blanks", 200):
			_say("error", at + ".blanks", "There are %d blanks, at most %d." % [_blanks.size(), r.limit("blanks", 200)])
			continue
		for b in _blanks:
			if not r.is_name(b) or b in TAKEN or w.steps.has(b):
				_say("error", at + ".blanks", "\"%s\" can't be the name of a blank." % str(b).left(60))
			_known(at + ".blanks", _blanks[b], _as_set(["group", "place", "path", "side", "seat", "text", "time", "number", "talk", "goal", "person", "yes_no"]), "kind of blank")
		_it = true
		_steps(at + ".do", o.get("do"))
		if circles.has(n):
			_say("error", at, "This own step uses itself, so it would never finish.")
	_ready_made = false
	_blanks = {}
	_it = false


const TAKEN := ["it", "seen", "seen_at", "meanwhile", "as", COMMENT]


## The own steps that would never finish. Who uses nobody of them is taken away, and who isn't used by them, until nothing changes.
func _in_circles() -> Dictionary:
	var left := {}
	for n in _own:
		left[n] = true
	for backwards in [false, true]:
		var ways := {}              # who has to go first -> who waits for that
		var count := {}
		for n in left:
			for to in _in_own(n).used:
				if left.has(to):
					ways.get_or_add(n if backwards else to, []).append(to if backwards else n)
					count[to if backwards else n] = count.get(to if backwards else n, 0) + 1
		var free := left.keys().filter(func(n): return not count.has(n))
		while not free.is_empty():
			var n = free.pop_back()
			left.erase(n)
			for other in ways.get(n, []):
				count[other] -= 1
				if count[other] == 0:
					free.append(other)
	return left


## What is in an own step, looked at once, because any number of steps may use it.
func _in_own(n: String) -> Dictionary:
	if not _uses_of.has(n):
		var about := {"used": {}, "waits": false, "with": {}, "sends": {}}
		for step in _all_steps(_entry(_own, n).get("do")):
			if step.get("use") is String:
				about.used[step.use] = true
			if step.has("wait_until") and not step.has("give_up"):
				about.waits = true
			for word in step:
				if step[word] is String and step[word].begins_with("$"):
					about["with"]["%s:%s" % [word, step[word]]] = true
					if word == "send":
						about.sends.get_or_add(step.send.substr(1), {})[_may_be_again(step)] = step
		_uses_of[n] = about
	return _uses_of[n]


## These steps and all inside of them, except those that are set aside. All go into one list, `out`, because lists joined at
## every level take a mod manager that reads this code in advance far too long.
func _all_steps(steps, out := []) -> Array:
	for step in steps if steps is Array else []:
		if step is Dictionary:
			out.append(step)
			for key in INNER:
				if step.get(key) is Array:
					_all_steps(step[key], out)
	return out


func _events() -> void:
	var events := _part("events")
	var stages: Array = _s.stages.slice(0, r.limit("stages", 100)) if _s.get("stages") is Array else []
	var calls := 0
	for n in events:
		var at := "events.%s" % n
		var e := _entry(events, n)
		_labels(at, e)
		if not e.has("when"):
			_say("error", at, "This event has no condition. Add \"when\".")
		else:
			_asked_again = true
			_notice = false
			_turned = false
			_calls = []
			_may_call = true
			_condition(at + ".when", e.when, 0)
			_may_call = false
			_asked_again = false
			if _calls.size() > 1:
				_say("error", at + ".when", "An event can wait for only one call. Give each its own event.")
			elif _calls.size() == 1:
				calls += 1
				if e.has("stays_true"):
					_say("error", at, "A call is true only for a moment, so \"stays_true\" doesn't fit with \"called\".")
		if e.has("stays_true"):
			_a_time(at + ".stays_true", e.stays_true)
		if e.has("stage"):
			if _known(at + ".stage", e.stage, _as_set(stages), "stage"):
				_seen["listens:" + e.stage] = at
		if e.has("off"):
			_yes_no(at + ".off", e.off)
		if e.has("repeat"):
			var repeat := _entry(e, "repeat", at + ".repeat")
			_unknown(at + ".repeat", repeat, ["most", "rest"])
			if not repeat.has("rest"):
				_say("error", at + ".repeat", "A repeating event needs \"rest\", the time between two runs.")
			elif _a_time(at + ".repeat", repeat.rest) and repeat.rest.trim_prefix("0") in [":00", "0:00"]:
				_say("error", at + ".repeat", "The rest has to be at least one second.")
			if repeat.has("most") and (not _is_whole(repeat.most) or repeat.most < 1):
				_say("error", at + ".repeat", "\"most\" is a whole number from 1.")
			elif not _is(repeat.get("most"), 1) and _waits_for_ever(e.get("do")):
				_say("warning", at, "This event repeats, but only when its steps are through, and a \"wait_until\" without \"give_up\" can hold them up for ever. Add \"give_up\".")
		_it = true
		_caused = e.has("when")
		_blanks = {"seen": "group", "seen_at": "place"} if _notice and e.has("when") else {}
		_steps(at + ".do", e.get("do"))
		_taken_alive(at + ".do", e.get("do"), [_alive_in(e.get("when"))])
		_it = false
		_caused = true
		_blanks = {}
	if calls > r.limit("calls", 6):
		_say("error", "events", "%d events wait for a call. At most %d can." % [calls, r.limit("calls", 6)])
	for i in range(1, stages.size()):
		if not _seen.has("stage:%s" % str(stages[i])):
			_say("warning", "stages", "No event ever goes to the stage \"%s\"." % str(stages[i]).left(60))


var _calls := []                 # where the event that is looked at asks for a call
var _may_call := false

## Whether these steps, or own steps they use, may wait without an end.
func _waits_for_ever(steps) -> bool:
	var seen := {}
	for step in _all_steps(steps):
		if step.has("wait_until") and not step.has("give_up"):
			return true
		if step.get("use") is String:
			seen[step.use] = true
	var todo := seen.keys()
	while not todo.is_empty():
		var own := _in_own(todo.pop_back())
		if own.waits:
			return true
		for n in own.used:
			if not seen.has(n):
				seen[n] = true
				todo.append(n)
	return false


# Somebody who may be dead by then can't give up. `known` has, for each condition met on the way here, who is alive then.
func _taken_alive(at: String, steps, known: Array) -> void:
	for i in steps.size() if steps is Array else 0:
		var step = steps[i]
		if not step is Dictionary:
			continue
		var here := "%s[%d]" % [at, i]
		var who = step.get("surrender")
		if who is String and _people.has(who) and not _part("groups").has(who):
			var p := _entry(_people, who)
			var safe := _is(p.get("if_dead"), "protected") or _is(p.get("protected"), "wounded_only") or _is(p.get("protected"), "full")
			if not safe and not known.any(func(alive): return alive.has(who)):
				_say("warning", here, "\"%s\" may be dead by then. Ask for \"not\" \"dead\" first, or protect them with \"protected\": \"full\"." % who)
		for key in INNER:
			if step.get(key) is Array:
				var more := known
				if key == "then":
					more = known + [_alive_in(step.get("if"))]
				elif key == "else":
					more = known + [_alive_in(step.get("if"), true)]
				elif step.has("while"):
					more = known + [_alive_in(step.while)]
				_taken_alive("%s.%s" % [here, key], step[key], more)


## Who has to be alive for this condition to be met, or not to be met if `turned`.
func _alive_in(c, turned := false) -> Dictionary:
	if not c is Dictionary:
		return {}
	if c.has("not"):
		return _alive_in(c["not"], not turned)
	for key in ["all", "any"]:
		if c.get(key) is Array:
			var out := {}
			for i in c[key].size():
				var here := _alive_in(c[key][i], turned)
				if (key == "all") != turned:
					out.merge(here)
				elif i == 0:
					out = here
				else:
					for who in out.keys():
						if not here.has(who):
							out.erase(who)
			return out
	var out := {}
	for who in [c.get("dead")] if turned else [c.get("wounded"), c.get("who") if c.has("enters") else null]:
		if who is String:
			out[who] = true
	return out


func _steps(at: String, steps) -> void:
	var list := _list(steps, at)
	if list.size() > r.limit("steps_in_list", 200):
		_say("error", at, "A list has at most %d steps." % r.limit("steps_in_list", 200))
	var some := false
	var over := ""
	for i in list.size():
		var here := "%s[%d]" % [at, i]
		if list[i] is Dictionary and list[i].keys() == [COMMENT]:
			if not list[i][COMMENT] is String:
				_say("error", here, "A comment is text.")
			continue
		if over != "":
			_say("error", here, "This is never reached, because \"%s\" stands before it. It has to be the last step." % over)
			over = ""
		some = true
		_step(here, list[i])
		if list[i] is Dictionary:
			for word in ["return", "break"]:
				if list[i].has(word):
					over = word
	if not some and steps is Array:
		_say("warning", at, "Nothing happens here.")


## Steps inside of a step. What is noted in them is gone afterwards.
func _inner(at: String, steps, name := "", kind := "", loop := false) -> void:
	var before := [_blanks, _in_loop]
	_blanks = _blanks.duplicate()
	_in_loop = loop or _in_loop
	if name != "":
		_blanks[name] = kind
	_deep += 1
	if _deep >= r.limit("step_depth", 8):
		_say("error", at, "These steps are nested too deeply, at most %d levels." % r.limit("step_depth", 8))
	else:
		_steps(at, steps)
	_deep -= 1
	_blanks = before[0]
	_in_loop = before[1]


## Whether one of these steps may take time, or leave the round early.
func _rests(steps) -> bool:
	return _all_steps(steps).any(func(x): return ["wait", "wait_until", "while", "talk", "send", "use", "break", "return", "end"].any(func(word): return x.has(word)) or _is(x.get("and_wait"), true))


## How many steps these are at least when nothing holds them up, counted as the engine does: the end of a round is one, too.
func _at_once(steps) -> int:
	var sum := 0
	for x in steps if steps is Array else []:
		if x is Dictionary and x.keys() != [COMMENT]:
			sum += 1
			if x.has("repeat") and _is_number(x.get("times")):
				sum += int(clampf(x.times, 0, 100)) * (_at_once(x.repeat) + 1)
			sum = mini(sum, 1000000)
	return sum


## A name for a result or a counter. "" if it can't be used.
func _new_name(at: String, name) -> String:
	if name == null:
		_say("error", at, "The name is missing here.")
	elif not r.is_name(name) or name in TAKEN:
		_say("error", at, "%s can't be a name here. Names are small letters, digits and _, and begin with a letter." % JSON.stringify(name).left(60))
	elif _blanks.has(name):
		_say("error", at, "\"%s\" is there already. Take another name." % name)
	elif _blanks.size() >= r.limit("blanks", 200):
		_say("error", at, "There are more than %d names here. Do without some of them." % r.limit("blanks", 200))
	elif _all_values().has(name) and not _ready_made:
		_say("error", at, "There is a value called \"%s\". Take another name." % name)
	else:
		return name
	return ""


# If, repeats, results: the steps that steer others.
func _steer(at: String, word: String, step: Dictionary) -> void:
	var about: Dictionary = w.steps[word]
	_unknown(at, step, [word, "meanwhile"] + about.get("with", {}).keys() + about.get("may", {}).keys())
	for key in about.get("with", {}):
		if not step.has(key):
			_say("error", at, "This step needs \"%s\"." % key)
	if step.has("meanwhile") and word in ["let", "return", "break"]:
		_say("error", at, "\"meanwhile\" has no meaning here.")
	match word:
		"if", "while":
			var before := _asked_again
			_asked_again = word == "while"
			_condition("%s.%s" % [at, word], step[word], 0)
			_asked_again = before
			for key in ["then", "else"] if word == "if" else ["do"]:
				if step.has(key):
					_inner("%s.%s" % [at, key], step[key], "", "", word == "while")
		"repeat":
			if step.has("times"):
				_kind(at + ".times", "number", step.times)
				_within(at + ".times", "times", step.times, about)
				if _is_number(step.times) and not _is_whole(step.times):
					_say("error", at + ".times", "This has to be a whole number.")
				elif _is_number(step.times) and step.repeat is Array and not _rests(step.repeat):
					var most: int = r.limit("steps_in_moment", 500)
					if _at_once([step]) > most:
						_say("warning", at, "These rounds run without a pause, and that makes more than %d steps in one moment. Then all events are stopped. Put a \"wait\" among the steps, or take fewer rounds." % most)
			_inner(at + ".repeat", step.repeat, _new_name(at + ".as", step["as"]) if step.has("as") else "", "number", true)
		"each":
			var name := _new_name(at + ".as", step.get("as")) if step.has("as") else ""
			var names := []
			if step.each is Dictionary and step.each.has("list"):
				_unknown(at + ".each", step.each, ["list"])
				_known(at + ".each.list", step.each.list, _part("lists"), "list")
				names = _in_list(step.each.list)
			elif step.each is Dictionary:
				_unknown(at + ".each", step.each, ["of"])
				_kind(at + ".each.of", "side", step.each.get("of"))
				names = _of_side(step.each.get("of"))
			else:
				_kind(at + ".each", "groups", step.each)
				names = step.each.filter(func(n): return n is String and _part("groups").has(n)) if step.each is Array and step.each.size() <= r.limit("groups_in_list", 40) else []
			var done := {}              # with each of them. Many steps may do the same
			var sends := {}             # whether they come again -> such a step
			for inside in _all_steps(step.get("do")):
				for key in inside:
					if inside[key] is String and name != "" and inside[key] == "$" + name:
						if w.steps.has(key):
							done[key] = true
						if inside.has("use"):
							done["order"] = true
							if inside.use is String:
								if _own_step_does(inside.use, "send", key):
									done["send"] = true
								sends.merge(_in_own(inside.use).sends.get(key, {}))
						elif key == "send":
							sends[_may_be_again(inside)] = inside
			for what in done:
				for n in names:
					_seen["%s:%s" % [what, n]] = at
			for n in names if not sends.is_empty() else []:
				for step_ in sends.values():
					_sent(n, step_, at)
			_inner(at + ".do", step.get("do", []), name, "group", true)
		"let":
			var name := _new_name(at + ".let", step["let"])
			if step.has("to"):
				_kind(at + ".to", "anything", step.to)
				if name != "":
					_blanks[name] = _kind_of(at + ".to", step.to)
		"return", "break":
			if not _is(step[word], true):
				_say("error", at, "This is written \"%s\": true." % word)
			if word == "break" and not _in_loop:
				_say("error", at, "\"break\" leaves a repetition, and there is none around it.")
		"aside":
			for x in _list(step.aside, at + ".aside"):
				if not x is Dictionary:
					_say("error", at + ".aside", "Every step is an entry with { }.")


# The groups of this side.
func _of_side(side) -> Array:
	if not side is String or not _part("sides").has(side):
		return []
	if not _joined.has("of side:" + side):
		_joined["of side:" + side] = _part("groups").keys().filter(func(n): return _is(_entry(_part("groups"), n).get("side"), side))
	return _joined["of side:" + side]


func _step(at: String, step) -> void:
	if r.stopped:
		return
	step = _as_entry(step, at)
	var word := _word(at, step, w.steps, "step")
	if word == "" or _not_yet(at, w.steps[word], word):
		return
	if step.has("meanwhile"):
		_yes_no(at + ".meanwhile", step.meanwhile)
	if word in ["if", "repeat", "each", "while", "let", "return", "break", "aside"]:
		_steer(at, word, step)
		return
	var value = step[word]
	var about: Dictionary = w.steps[word]
	if word == "use":
		if not _joined.has("own"):
			_joined["own"] = _own.merged(w.get("ready", {}).get("own_steps", {}))
		if not _known(at, value, _joined.own, "own step"):
			return
		var blanks = _entry(_own, value).get("blanks", {})
		if not blanks is Dictionary or blanks.size() > r.limit("blanks", 200):          # which is a mistake of its own
			return
		_unknown(at, step, ["use", "meanwhile"] + blanks.keys())
		for b in blanks:
			if not step.has(b):
				_say("error", at, "The blank \"%s\" isn't filled in." % b)
			elif blanks[b] is String:
				_kind("%s.%s" % [at, b], blanks[b], step[b])
				if blanks[b] == "talk" and step[b] is String and _own_step_does(value, "talk", b):
					_seen["talk:" + step[b]] = at
				if blanks[b] == "achievement" and step[b] is String:
					_seen["award:" + step[b]] = at
				if blanks[b] == "group" and step[b] is String:
					_seen["order:" + step[b]] = at       # what the own step does with it isn't followed further
					_seen["send:" + step[b]] = at if _own_step_does(value, "send", b) else _seen.get("send:" + step[b])
					if _seen["send:" + step[b]] == null:
						_seen.erase("send:" + step[b])
					_sent_inside(value, b, step[b], at)
		return
	# Orders look at theirs themselves. What is usual anyway does no harm.
	for key in about.get("soon_fields", []) if word != "order" else []:
		if step.has(key) and not _is(step[key], str(about.get("usual", {}).get(key, ""))):
			_say("error", "%s.%s" % [at, key], "\"%s\" is planned, but this version of the Box doesn't know it yet." % step[key])
	if _is_list_in(about, word, value):
		for n in _in_list(value):
			_seen["order:" + n] = at          # whoever is picked from it may get an order
	else:
		_kind("%s.%s" % [at, word], about.takes, value)
	# Nobody picks among those who aren't there yet for anything but to send them.
	if word == "pick" and step.get("only") is String and step.only in ["waiting", "away"]:
		for n in value if value is Array else _in_list(value) if value is String else []:
			if n is String:
				_seen["send:" + n] = at
	if value is String:
		_seen["%s:%s" % [word, value]] = at
	if word == "order":
		_order(at, step, ["order", "do", "meanwhile", "and_wait", "give_up", "as"], value)
		if value is String and _is(step.get("do"), "hold"):
			_seen["hold:" + value] = at
		for key in ["and_wait", "give_up"]:
			if step.has(key):
				_kind("%s.%s" % [at, key], about.may[key], step[key])
		if step.has("as") and not _is(step.get("and_wait"), true):
			_say("error", at, "An order gives a result only with \"and_wait\": true.")
		_result(at, step, about)
		return
	_fields(at, step, about, [word, "meanwhile"] + (["as"] if about.has("gives") else []), "step")
	_result(at, step, about)
	if word in ["card", "mark", "look"]:
		_seen_by_both(at, step, "to")
	if word == "end" and value is String:
		_whose_ending(at, step, value)
	if word in ["set", "add"] and _is(value, "difficulty"):
		_say("error", at, ONLY_PICKED)
	elif word in ["set", "add"] and value is String and _all_values().has(value):
		if word == "set" and step.has("to"):
			_fits(at, value, step.to)
		elif word == "add" and not _is(_entry(_all_values(), value).get("type"), "number"):
			_say("error", at, "\"%s\" isn't a number, so nothing can be added." % value)
	if word in ["countdown", "show"] and value is String and _all_values().has(value):
		var number := _entry(_all_values(), value)
		if not _is(number.get("type"), "number"):
			_say("error", at, "\"%s\" isn't a number, so it can't be %s." % [value, "shown" if word == "show" else "counted down"])
		elif word == "countdown" and _eye_pays_with(value):
			_say("error", at, "\"%s\" is a resource in Gods Eye View, so it can't be a countdown, too." % value)
		elif word == "countdown" and (_is_number(number.get("least")) and number.least > 0 or _is_number(number.get("most")) and _is_time(step.get("for")) and number.most < _seconds(step["for"])):
			_say("error", at, "\"%s\" can't hold this countdown. Its \"least\" and \"most\" have to leave room for everything from 0 to the start." % value)
	if word == "pick_place" and not step.has("as"):
		_say("error", at, "This step only picks a place. Say with \"as\" how the steps after it call the place.")
	if word in ["nearest", "pick"] and not step.has("as"):
		_say("error", at, "This step only finds a group. Say with \"as\" how the steps after it call the group.")
	if word == "pick" and step.has("as") and step.get("only") in ["waiting", "away"] and value is Array:   # taken in order to be sent
		for n in value:
			if n is String and _part("groups").has(n):
				_seen["send:" + n] = at
				_seen["on_field:" + n] = at
	if word == "warn" and not _caused:
		_say("warning", at, "Nobody set this event off, so nobody can tell the others. It needs a \"when\" about a group.")
	if word == "send" and value is String and _part("groups").has(value):
		_seen["on_field:" + value] = at
		_sent(value, step, at)
	if word == "wait" and step.has("up_to") and _is_time(value) and _is_time(step.up_to) and _seconds(step.up_to) < _seconds(value):
		_say("error", at, "\"up_to\" is shorter than \"wait\".")
	if word == "owner" and step.get("to") is String and step.to == "player" and not step.has("seat") and value is String and not value.begins_with("$") and not _entry(_part("groups"), value).has("seat") and not _any_player_leads(_entry(_part("groups"), value)):
		_seen["handed:" + value] = at
	if word == "may_lead" and value is String and not _is(step.get("on"), false):
		_seen["opened:" + value] = at
	if word == "owner" and step.has("seat"):
		if not _is(step.get("to"), "player"):
			_say("error", at + ".seat", "Only \"player\" goes with \"seat\".")
		elif value is String and step.seat is String and _part("groups").has(value) and _part("seats").has(step.seat) and not _is(_entry(_part("seats"), step.seat).get("side"), _entry(_part("groups"), value).get("side")):
			_say("error", at + ".seat", "This seat is on another side.")
	if word == "owner" and _is(step.get("lend"), true) and _is(step.get("to"), "player"):
		_say("error", at + ".lend", "\"lend\" is for handing a player's group to somebody else.")
	if word == "event" and value is String and step.get("on") is bool and step.on:
		_seen["turned_on:" + value] = at


## Whether this group may come onto the field this way. One that only comes again may be there from the start.
func _sent(group: String, step: Dictionary, at: String) -> void:
	if not _may_be_again(step):
		_seen["first:" + group] = at
	elif not _list(_entry(_part("groups"), group).get("people", []), "").is_empty():
		_say("error", at, "\"%s\" has people with a name, and they come only once. Take \"anew\" away, or send a group without people." % group)


func _may_be_again(step: Dictionary) -> bool:
	return step.has("anew") and not _is(step.anew, false)


func _result(at: String, step: Dictionary, about: Dictionary) -> void:
	if not step.has("as") or not about.has("gives"):
		return
	if step.has("meanwhile"):
		_say("error", at, "A step with a result can't run \"meanwhile\": nobody would wait for the result.")
	var name := _new_name(at + ".as", step["as"])
	if name != "":
		_blanks[name] = str(about.gives)


# Whether the battle is over anyway once this person has died, because keeping them alive is a goal that counts from the start.
func _lost_without(person: String) -> bool:
	for n in _part("goals"):
		var g := _entry(_part("goals"), n)
		if _is(g.get("do"), "keep_alive") and not _is(g.get("optional"), true) and not _is(g.get("waits"), true) and not g.has("after") and _is(g.get("person"), person):
			return true
	return false


static func at_first(g: Dictionary) -> String:
	return "order" if g.get("order") is Dictionary and g.order.get("do") is String and g.order["do"] == "hold" else ""


func _ai_leads(g: Dictionary) -> bool:
	if g.has("owner"):
		return _is(g.owner, "ai")
	return not g.has("seat") and _is(_entry(_part("sides"), g.get("side")).get("led_by"), "ai")


# A group without a seat belongs to all players of its side, if they may lead it.
func _any_player_leads(g: Dictionary) -> bool:
	return _is(g.get("players"), true) and _is(_entry(_part("sides"), g.get("side")).get("led_by"), "players")


## The same for a group that fills a blank of an own step.
func _sent_inside(own: String, blank: String, group: String, at: String) -> void:
	for step in _in_own(own).sends.get(blank, {}).values():
		_sent(group, step, at)


func _own_step_does(own: String, word: String, blank: String) -> bool:
	return _in_own(own)["with"].has("%s:$%s" % [word, blank])


func _order(at: String, o: Dictionary, base: Array, group) -> void:
	if not _known(at + ".do", o.get("do"), w.orders, "order") or _not_yet(at + ".do", w.orders[o.do], o.do):
		return
	var about: Dictionary = w.steps.order
	_unknown(at, o, base + about.may.keys())
	for key in ["place", "along", "vehicle", "forced", "spread"]:
		if o.has(key):
			_kind("%s.%s" % [at, key], about.may[key], o[key])
			_within("%s.%s" % [at, key], key, o[key], about)
	for key in ["for", "rounds", "quiet"]:
		if o.has(key):
			_kind("%s.%s" % [at, key], about.may[key], o[key])
			_within("%s.%s" % [at, key], key, o[key], about)
			if not key in w.orders[o.do].get("may", []):
				_say("error", "%s.%s" % [at, key], "\"%s\" has no \"%s\"." % [o.do, key])
	if o.do == "patrol" and not o.has("rounds") and _is(o.get("and_wait"), true) and not o.has("give_up"):
		_say("warning", at, "A patrol without \"rounds\" never ends, so this waits for the longest time.")
	for key in about.get("soon_fields", []):
		if o.has(key):
			_say("error", "%s.%s" % [at, key], "\"%s\" is planned, but this version of the Box doesn't know it yet." % key)
	var needs: Array = w.orders[o.do].needs
	if not needs.is_empty() and not needs.any(func(k): return o.has(k)):
		_say("error", at, "\"%s\" needs %s." % [o.do, " or ".join(needs.map(func(k): return "\"%s\"" % k))])
	if o.do == "ride" and o.get("vehicle") is String and _part("groups").has(o.vehicle):
		if o.vehicle == group or not _has_vehicle(_entry(_part("groups"), o.vehicle)):
			_say("error", at, "\"%s\" has no vehicle to ride in." % o.vehicle)


var _soldier_name := RegEx.create_from_string("^[\\p{L}0-9 .'-]{1,48}\\z")


func _condition(at: String, c, deep: int) -> void:
	if r.stopped:
		return
	if deep > r.limit("condition_depth", 12):
		_say("error", at, "These conditions are nested too deeply.")
		return
	c = _as_entry(c, at)
	var word := _word(at, c, w.conditions, "condition")
	if word == "" or _not_yet(at, w.conditions[word], word):
		return
	var value = c[word]
	var about: Dictionary = w.conditions[word]
	if about.takes == "conditions":
		var list := _list(value, "%s.%s" % [at, word])
		if list.is_empty() and value is Array:
			_say("error", at, "\"%s\" has no conditions in it." % word)
		for i in list.size():
			_condition("%s.%s[%d]" % [at, word, i], list[i], deep + 1)
		_unknown(at, c, [word])
		return
	if about.takes == "condition":
		_turned = not _turned
		_condition("%s.%s" % [at, word], value, deep + 1)
		_turned = not _turned
		_unknown(at, c, [word])
		return
	if c.values().has("$seen_at"):
		_say("error", at, "A condition can't ask about \"$seen_at\". Declare a place with \"seen_by\" and ask about that.")
		return
	if not _is_list_in(about, word, value):
		_kind("%s.%s" % [at, word], about.takes, value)
	_fields(at, c, about, [word], "condition")
	if word in ["notices", "shot_at", "low_ammo", "captured", "wounded", "hears"] and value is String and not value.begins_with("$"):
		_somebody[at] = value
	if word == "notices":
		_notices(at, c)
	if word == "hears" and c.get("sound") is String and _part("sounds").has(c.sound):
		var one := _entry(_part("sounds"), c.sound)
		if not one.has("carries") and not one.has("kind"):
			_say("warning", at, "Nobody hears \"%s\", because it has neither a \"kind\" nor \"carries\"." % c.sound)
	if word == "held" and c.get("by") is String and _part("posts").has(value) and _part("posts")[value] is Dictionary:
		var can = _part("posts")[value].get("held_by")
		if can is Array and _people.has(c.by) and not c.by in can:
			_say("error", at, "\"%s\" isn't in \"held_by\" of this post, so this never becomes true." % c.by)
	if word == "called":
		_calls.append(at)
		if not _may_call:
			_say("error", at, "\"called\" only stands in the \"when\" of an event. Write an event that begins with the call.")
		elif _turned or at.contains(".not"):
			_say("error", at, "\"called\" can't stand inside of \"not\", because then there is nothing to press.")
	if word == "ran_out" and value is String:
		_seen["ran_out?:" + value] = at
	if word == "dead" and value is String:
		_seen["dead?" + value] = at
	if word in ["arrived", "gave_up"] and value is String:
		_seen["ordered?:" + value] = at
	if word == "enters" and c.has("share") and c.get("who") is String and _part("sides").has(c.who):
		_say("error", at, "\"share\" needs a group, not a side. Use \"at_least\" with a number.")
	if word == "enters" and c.get("who") is String and _people.has(c.who) and (c.has("share") or c.has("at_least")):
		_say("error", at, "\"%s\" is one person, so leave out \"share\" and \"at_least\"." % c.who)
	if word == "enters" and c.has("share") and c.has("at_least"):
		_say("error", at, "Use \"share\" or \"at_least\", not both.")
	if word == "value" and value is String and _all_values().has(value):
		var type = _entry(_all_values(), value).get("type")
		if c.has("equals"):
			_fits(at, value, c.equals)
		if (c.has("at_least") or c.has("at_most")) and not _is(type, "number"):
			_say("error", at, "\"%s\" isn't a number, so use \"equals\"." % value)
		for key in ["at_least", "at_most"]:
			if c.has(key):
				_within("%s.%s" % [at, key], key, c[key], about)
		if type in ["number", "word"] and not (c.has("equals") or c.has("at_least") or c.has("at_most")):
			_say("error", at, "Say what \"%s\" should be, with \"equals\"%s." % [value, ", \"at_least\" or \"at_most\"" if _is(type, "number") else ""])


func _notices(at: String, c: Dictionary) -> void:
	_notice = _notice or not _turned
	if c.notices is String:
		for n in _in_list(c.notices) if not _in_list(c.notices).is_empty() else [c.notices]:
			_noticing[n] = true
		if maxi(1, _in_list(c.notices).size()) * maxi(1, _in_list(c.get("what")).size()) > r.limit("watched_groups", 60):
			_say("error", at, "These two lists make more than %d pairs to watch. Ask about a side instead of one of them." % r.limit("watched_groups", 60))
		if _is(_entry(_part("groups"), c.notices).get("owner") if _part("groups").has(c.notices) else null, "frozen") and not _seen.has("owner:" + c.notices):
			_say("note", at, "\"%s\" begins frozen, and frozen men notice nothing." % c.notices)
	var ours := _side_of(c.notices)
	if ours != "" and ours == _side_of(c.get("what")):
		_say("warning", at, "Both are on the side \"%s\". Only enemies are noticed." % ours)


## The side of a side, group or person. "" if there is none, or it is only known in the battle.
func _side_of(who) -> String:
	if not who is String:
		return ""
	if _part("sides").has(who):
		return who
	if not _in_list(who).is_empty():
		var sides := {}
		for n in _in_list(who):
			sides[_side_of(n)] = true
		return sides.keys()[0] if sides.size() == 1 else ""
	for part in [_part("groups"), _people]:
		if part.has(who):
			var side = _entry(part, who).get("side")
			return side if side is String else ""
	return ""


func _can_end() -> void:
	var goals := _part("goals").values().filter(func(g): return g is Dictionary)
	var ends := _seen.keys().filter(func(k): return k.begins_with("end:")).map(func(k): return k.trim_prefix("end:"))
	var by_goals: bool = _s.get("ends_by", "goals") is String and _s.get("ends_by", "goals") == "goals"
	# What only has to last until the end brings none.
	var counts := goals.any(func(g): return not _is(g.get("optional"), true) and not _is(g.get("once_open"), true) and not _is(g.get("unless_failed"), true))
	if ends.is_empty() and not (by_goals and counts):
		_say("error", "goals", "Nothing can end this scenario: %s" % ("it has no goal that counts, and no event that ends it." if by_goals else "it ends by events, but no event has an \"end\" step."))
	var won: bool = by_goals and counts
	for e in ends:
		won = won or e == "won" or _is(_entry(_part("endings"), e).get("result"), "won")
	if not won and not (ends.is_empty() and not counts):
		_say("warning", "events", "No way to win was found.")
	if _against() and by_goals and counts:
		for side in _led:
			if not goals.any(func(g): return _is(g.get("side"), side) and not _is(g.get("optional"), true)):
				_say("note", "sides.%s" % side, "This side has no goal that counts, so it wins only when the others fail or have nobody left.")
	for e in _part("endings"):
		if not e in ends and not e in ["won", "lost"]:
			_say("warning", "endings.%s" % e, "No event leads to this ending.")
	for n in _part("goals"):
		var g := _entry(_part("goals"), n)
		if _is(g.get("waits"), true) and not _seen.has("start:" + n):
			_say("warning", "goals.%s" % n, "This goal waits, but no event ever starts it.")
		if _seen.has("start:" + n) and not _is(g.get("waits"), true) and not g.has("after"):
			_say("warning", "goals.%s" % n, "An event starts this goal, but it is there from the start. Add \"waits\": true.")
		# With more than two sides "Be the last one left" is a goal that no event has to finish.
		if g.get("do") is String and g.do == "story" and not _is(g.get("unless_failed"), true) and _led.size() < 3 and not (_seen.has("finish:" + n) or _seen.has("fail:" + n)):
			_say("warning", "goals.%s" % n, "No event ever finishes or fails this goal.")
		elif _is(g.get("unless_failed"), true) and not _seen.has("fail:" + n):
			_say("warning", "goals.%s" % n, "No event ever fails this goal, so everybody reaches it.")
	if by_goals and counts and not _against():
		_too_late()
	for n in _part("events"):
		if _is(_entry(_part("events"), n).get("off"), true) and not _seen.has("turned_on:" + n):
			_say("warning", "events.%s" % n, "This event starts turned off, and nothing turns it on.")
	for n in _all_values():
		if _seen.has("ran_out?:" + n) and not _seen.has("countdown:" + n):
			_say("warning", _seen["ran_out?:" + n], "No event ever lets \"%s\" count down, so it never runs out." % n)
	for n in _part("talks"):
		if not _seen.has("talk:" + n):
			_say("note", "talks.%s" % n, "No event starts this talk.")
		elif _entry(_part("talks"), n).has("then_ask"):
			_answers_count(n)
	_hidden_deadlines()


## After the events, because one of them may be what gives an achievement.
func _achievements() -> void:
	for n in _part("achievements"):
		var at := "achievements.%s" % n
		var a := _entry(_part("achievements"), n)
		if a.has("title"):
			_short(at + ".title", a.title, r.limit("name_letters", 48))
		else:
			_say("error", at + ".title", "The title is missing here.")
		if a.has("about"):
			_text(at + ".about", a.about)
		else:
			_say("warning", at, "Without \"about\" nobody reads what to do for this achievement.")
		if a.has("secret"):
			_yes_no(at + ".secret", a.secret)
		if a.has("goal") and _known(at + ".goal", a.goal, _part("goals"), "goal") and _is(_entry(_part("goals"), a.goal).get("do"), "story") \
			and not _seen.has("finish:" + a.goal) and not _is(_entry(_part("goals"), a.goal).get("unless_failed"), true) and _led.size() < 3:
			_say("warning", at, "No event ever finishes the goal \"%s\", so nobody earns this." % a.goal)
		if a.has("ending"):
			_known(at + ".ending", a.ending, _names_of(["won or lost", "endings"]), "ending")
		if a.has("within") and _a_time(at + ".within", a.within) and _seconds(a.within) == 0:
			_say("error", at + ".within", "Nobody can be this quick.")
		if a.has("level") and _known(at + ".level", a.level, w.get("difficulty", {}).get("levels", {}), "difficulty"):
			var levels: Dictionary = r.levels(_s)
			if a.level != "easy" and (levels.is_empty() and a.level == "hard" or not levels.is_empty() and not levels.has(a.level)):
				_say("warning", at + ".level", "This mission can't be played on this difficulty, so nobody earns this.")
		if a.has("lost_at_most") and (not _is_whole(a.lost_at_most) or a.lost_at_most < 0 or a.lost_at_most > 10000):
			_say("error", at + ".lost_at_most", "This has to be a whole number from 0 to 10000.")
		if not a.has("goal") and not a.has("ending") and not _seen.has("award:" + n):
			_say("warning", at, "Nothing gives this achievement. Say with which goal or ending it is earned, or award it in an event.")


## A question is a promise: whatever players answer, something has to come of it.
func _answers_count(n: String) -> void:
	var ask = _part("talks")[n].then_ask
	if not ask is Dictionary or not ask.get("choices") is Array or ask.choices.size() < 2:
		return
	for c in ask.choices.slice(0, r.limit("choices", 4)):
		for v in c["set"] if c is Dictionary and c.get("set") is Dictionary else {}:
			if _remember.has(v) or _is_read(v):
				return
	_say("warning", "talks.%s.then_ask" % n, "Nothing asks what was answered here, so it makes no difference.")


## Whether anything looks at this value: a condition, a sum, a text, or a group that comes only with it.
func _is_read(v: String) -> bool:
	if not _joined.has("readers"):
		_joined["readers"] = JSON.stringify([_part("events"), _part("own_steps"), _part("goals"), _part("posts"), _part("groups"), _part("talks"), _part("endings"), _part("music"), _part("achievements"), _s.get("briefing")])
	var all: String = _joined.readers
	if all.contains("\"value\":\"%s\"" % v) or all.contains("{%s}" % v) or all.contains("\"show\":\"%s\"" % v) or all.contains("\"%s\":" % v) and _part("groups").values().any(func(g): return g is Dictionary and g.get("with") is Dictionary and g["with"].has(v)):
		return true
	# A sum names it as a word.
	return RegEx.create_from_string("\"=[^\"]*\\b%s\\b" % v).search(all) != null


# Somebody speaks when the time begins, or in its second half.
func _was_told(when: Dictionary, after: String) -> bool:
	var speaks := func(e: Dictionary) -> bool: return e.get("do") is Array and e["do"].any(func(x): return x is Dictionary and (x.has("talk") or x.has("card")))
	if when.has("since"):
		return speaks.call(_entry(_part("events"), when.since))
	return _part("events").values().any(func(e):
		if not e is Dictionary or not speaks.call(e):
			return false
		for one in [e.get("when")] + (e.when["all"] if e.get("when") is Dictionary and e.when.get("all") is Array else []):
			if one is Dictionary and one.get("after") is String and _is_time(one.after) and _seconds(one.after) * 2 >= _seconds(after) and _seconds(one.after) < _seconds(after):
				return true
		return false)


## Whoever loses because time is up has to have known. A countdown says it, and so does somebody who speaks of it.
func _hidden_deadlines() -> void:
	# Between several sides, one wins by the clock or nobody does, and that is another matter.
	if _against() or _seen.keys().any(func(k): return k.begins_with("countdown:")):
		return
	for n in _part("events"):
		var e := _entry(_part("events"), n)
		var after = e.when.get("after") if e.get("when") is Dictionary else null
		if not after is String or not _is_time(after) or _seconds(after) < DEADLINE or not e.get("do") is Array or _was_told(e.when, after):
			continue
		for step in e["do"]:
			if step is Dictionary and (step.has("fail") or step.get("end") is String and (step.end == "lost" or _is(_entry(_part("endings"), step.end).get("result"), "lost"))):
				_say("warning", "events.%s.when" % n, "The players lose here because %s are over, and no \"countdown\" shows it." % after)
				break


# With the last goal that counts the mission is won at once. Enemies who are sent by that very goal come for nothing, and the
# maker of "take the village, then they want it back" wonders where they are.
func _too_late() -> void:
	var goals := _part("goals")
	var needed := goals.keys().filter(func(n): return not ["optional", "once_open", "unless_failed"].any(func(f): return _is(_entry(goals, n).get(f), true)))
	var firsts := {}                 # goals that another one waits for, so they are never the last
	for n in needed:
		if _entry(goals, n).get("after") is String:
			firsts[_entry(goals, n).after] = true
	var last := needed.filter(func(n): return not firsts.has(n))
	if last.size() != 1:             # nobody can tell which of several comes last
		return
	for n in _part("events"):
		var e := _entry(_part("events"), n)
		var when = e.get("when")
		var all: Array = when.all if when is Dictionary and when.get("all") is Array else [when]
		if not all.slice(0, 20).any(func(c): return c is Dictionary and _is(c.get("done"), last[0])) or not e.get("do") is Array:
			continue
		# Unless it opens one that counts from then on.
		if e["do"].slice(0, 100).any(func(step): return step is Dictionary and step.get("start") is String and _is(_entry(goals, step.start).get("once_open"), true)):
			continue
		for i in mini(e["do"].size(), 100):
			var step = e["do"][i]
			if step is Dictionary and step.get("send") is String and _part("groups").has(step.send) and not _side_of(step.send) in _led:
				_say("warning", "events.%s.do.%d" % [n, i], "The mission is won as soon as \"%s\" is reached, so \"%s\" comes too late." % [last[0], step.send])
				break


# --- Kinds of entries

## Checks the fields that words.json lists for one word.
func _fields(at: String, entry: Dictionary, about: Dictionary, base: Array, what: String) -> void:
	var need: Dictionary = about.get("with", {})
	var may: Dictionary = about.get("may", {})
	for key in need:
		if not entry.has(key):
			_say("error", at, "This %s needs \"%s\"." % [what, key])
		else:
			if not _is_list_in(about, key, entry[key]):
				_kind("%s.%s" % [at, key], need[key], entry[key])
	for key in may:
		if entry.has(key) and not _is_list_in(about, key, entry[key]):
			_kind("%s.%s" % [at, key], may[key], entry[key])
	for key in entry:
		if about.get("least", {}).has(key) or about.get("most", {}).has(key):
			_within("%s.%s" % [at, key], key, entry[key], about)
	if about.has("one_of") and not about.one_of.any(func(k): return entry.has(k)):
		_say("error", at, "This %s needs %s." % [what, " or ".join(about.one_of.map(func(k): return "\"%s\"" % k))])
	if what != "goal":
		_unknown(at, entry, base + need.keys() + may.keys())


## Whether a list of groups stands where this word can take one. "lists" in words.json names those fields.
func _is_list_in(about: Dictionary, key: String, value) -> bool:
	return value is String and key in about.get("lists", []) and _part("lists").has(value)


## Whether a number is within the limits that the word list gives for this field.
func _within(at: String, key: String, value, about: Dictionary) -> void:
	if _is_number(value) and about.get("least", {}).has(key) and about.get("most", {}).has(key) and (value < about.get("least", {}).get(key, -1e9) or value > about.get("most", {}).get(key, 1e9)):
		_say("error", at, "This has to be a number from %s to %s." % [_script._number(about.least[key]), _script._number(about.most[key])])


func _not_yet(at: String, about: Dictionary, word: String) -> bool:
	if about.get("soon", false):
		_say("error", at, "\"%s\" is planned, but this version of the Box doesn't know it yet." % word)
	return about.get("soon", false)


# --- Sums

const NUMBERS := ["number", "time", "percent"]

## The kind of what a sum gives: "number", "yes_no", "word", or for a result by itself its own kind. "" if it is wrong, after saying so.
func _sum(at: String, text: String) -> String:
	if not _sums.has(text):
		_sums[text] = _script.sum(text) if text.length() <= r.limit("sum_letters", 1000) else {}
	if _sums[text].is_empty():
		var why: String = " %s" % _script._found[0].text if not _script._found.is_empty() else ""
		_say("error", at, "This sum can't be read: %s.%s" % [text.left(60), why])
		return ""
	r.sums[text] = _sums[text]
	return _sum_kind(at, _sums[text])


func _sum_kind(at: String, e: Dictionary) -> String:
	match e.k:
		"number":
			return "number"
		"text":
			return "word"
		"bool":
			return "yes_no"
		"name":
			if e.v == "it" and _it:
				return "group"
			if _blanks.has(e.v):
				return "number" if _blanks[e.v] in NUMBERS else str(_blanks[e.v])
			if _all_values().has(e.v):
				return {"number": "number", "switch": "yes_no", "word": "word"}.get(_entry(_all_values(), e.v).get("type"), "")
			_say("error", at, "There is no value or result called \"%s\" here." % e.v.left(60), _near(e.v, _all_values().keys() + _blanks.keys()))
			return ""
		"minus":
			return _needs_numbers(at, [e.e], "number")
		"not":
			var kind := _sum_kind(at, e.e)
			if kind == "number":
				_say("error", at, "\"not\" needs something that is true or false. Compare the number, such as waves > 0.")
				return ""
			return "yes_no" if kind != "" else ""
		"call":
			if e.f in ["men", "vehicles", "men_at_start", "vehicles_at_start", "men_lost", "vehicles_lost", "players"]:
				var kind := "side" if e.f == "players" else "group_or_side"
				var what: Dictionary = e.args[0]
				if what.k == "text":
					if kind == "side" or not _part("lists").has(what.v):
						_kind(at, kind, what.v)
				else:
					var got := _sum_kind(at, what)
					if got != "" and not _blank_fits(got, kind):
						_say("error", at, "%s(...) needs a %s." % [e.f, "side" if kind == "side" else "group or a side"])
				return "number"
			if e.f == "notices":
				var ask := {}
				for i in e.args.size():
					if e.args[i].k == "text":
						if not _part("lists").has(e.args[i].v):
							_kind(at, "who", e.args[i].v)
						ask[["notices", "what"][i]] = e.args[i].v
					elif not _sum_kind(at, e.args[i]) in ["group", "side", "person"]:
						_say("error", at, "notices(...) needs a group, a side or a person.")
				_notices_in_sum(at, ask)
				return "number"
			if e.f == "math.random" and _asked_again:
				_say("error", at, "This is asked again and again, so the dice would be thrown each time. Use \"chance\", or throw them in a step before.")
			return _needs_numbers(at, e.args, "number")
	if e.op in ["+", "-", "*", "/", "%"]:
		return _needs_numbers(at, [e.l, e.r], "number")
	if e.op in ["<", "<=", ">", ">="]:
		return _needs_numbers(at, [e.l, e.r], "yes_no")
	var a := _sum_kind(at, e.l)
	var b := _sum_kind(at, e.r)
	if a == "" or b == "":
		return ""
	if e.op in ["==", "~="]:
		if (a in ["number", "yes_no"] or b in ["number", "yes_no"]) and a != b:
			_say("error", at, "These two can never be the same: one is a %s, the other a %s." % [a.replace("yes_no", "switch"), b.replace("yes_no", "switch")])
		return "yes_no"
	if a == "number" or b == "number":
		if a == b:                       # "waves or 5" as Lua means it would take 0 for yes
			_say("error", at, "\"%s\" joins things that are true or false. Compare the number, such as waves > 0." % e.op)
			return ""
		_say("error", at, "\"%s\" joins things that are true or false, and one of these is a number." % e.op)
		return ""
	return a if a == b else "yes_no"


func _notices_in_sum(at: String, ask: Dictionary) -> void:
	var before := _notice           # a sum doesn't say who was seen
	_notices(at, {"notices": ask.get("notices")}.merged(ask))
	_notice = before


func _needs_numbers(at: String, parts: Array, gives: String) -> String:
	for e in parts:
		var kind := _sum_kind(at, e)
		if kind == "":
			return ""
		if kind != "number":
			_say("error", at, "This sum needs numbers, and one of its parts is a %s." % kind.replace("yes_no", "switch").replace("_", " "))
			return ""
	return gives


## The kind of what a result will be.
func _kind_of(at: String, value) -> String:
	if value is String and value.begins_with("$"):
		return "group" if value == "$it" else str(_blanks.get(value.substr(1), ""))
	if value is String and value.begins_with("="):
		var before := _quiet
		_quiet = true                   # it was said before
		var kind := _sum(at, value)
		_quiet = before
		return kind
	return "number" if _is_number(value) else ("yes_no" if value is bool else "word")


func _is_sum(value) -> bool:
	return value is String and value.begins_with("=")


# What a kind of value is called where nothing stands yet. The others say so by themselves.
const MISSING := {"number": "number", "percent": "number", "yes_no": "answer", "sum": "comparison", "anything": "value", "groups": "list of groups",
	"places": "list of places"}

func _kind(at: String, kind: String, value) -> void:
	if value == null and MISSING.has(kind):
		_say("error", at, "The %s is missing here." % MISSING[kind])
		return
	if _is_sum(value) and kind in ["time", "number", "percent", "yes_no", "anything", "sum"]:
		var got := _sum(at, value)
		if got == "" or kind == "anything" and got in ["number", "yes_no", "word"]:
			return
		if kind in NUMBERS and got != "number":
			_say("error", at, "This sum has to give a number.")
		elif kind == "yes_no" and got != "yes_no":
			_say("error", at, "This sum has to be true or false.")
		elif kind == "sum" and got == "number":
			_say("error", at, "A number alone is neither true nor false. Compare it, such as %s > 0." % value)
		elif kind == "anything":
			_say("error", at, "A value can't hold a %s." % got.replace("_", " "))
		return
	if value is String and value.begins_with("$"):
		var blank: String = value.substr(1)
		if blank == "it" and _it:
			if not kind in ["group", "group_or_side", "who", "anything"]:
				_say("error", at, "\"$it\" is a group, and this has to be a %s." % kind.replace("_", " "))
		elif not _blanks.has(blank):
			_say("error", at, "There is no blank called \"%s\" here." % value, _near(value, _blanks.keys().map(func(b): return "$" + b)))
		elif not _blank_fits(str(_blanks[blank]), kind):
			_say("error", at, "The blank \"%s\" is a %s, and this has to be a %s." % [value, _blanks[blank], kind.replace("_", " ")])
		return
	if kind in ["group", "groups", "group_or_side", "who"] and value is String and _part("lists").has(value):
		_say("error", at, "\"%s\" is a list of groups, and this doesn't take one. Go through it: { \"each\": { \"list\": \"%s\" }, \"as\": \"g\", \"do\": [ ... \"$g\" ... ] }." % [value, value])
		return
	match kind:
		"time":
			_a_time(at, value)
		"text":
			_text(at, value)
		"number":
			if not _is_number(value) or absf(value) > 1e9:
				_say("error", at, "This has to be a number.")
		"percent":
			if not _is_number(value) or value < 0 or value > 100:
				_say("error", at, "This has to be a number from 0 to 100.")
		"yes_no":
			_yes_no(at, value)
		"sum":
			_say("error", at, "A sum is text that begins with =, such as \"=waves > 2\".")
		"groups":
			var list := _list(value, at)
			if value is Array and (list.is_empty() or list.size() > r.limit("groups_in_list", 40)):
				_say("error", at, "This is a list of 1 to %d groups." % r.limit("groups_in_list", 40))
			for i in list.size():
				_kind("%s[%d]" % [at, i], "group", list[i])
				if list[i] is String and not list[i].begins_with("$"):
					_seen["order:" + list[i]] = at       # whoever is picked from the list may get an order
		"group_or_side":
			_known(at, value, _names_of(["groups", "sides"]), "group or side")
		"places":
			var list := _list(value, at)
			if value is Array and (list.is_empty() or list.size() > r.limit("groups_in_list", 40)):
				_say("error", at, "This is a list of 1 to %d places." % r.limit("groups_in_list", 40))
			for i in list.size():
				_kind("%s[%d]" % [at, i], "place", list[i])
		"place", "path":
			if _known(at, value, _part("places"), "place"):
				var is_path := _entry(_part("places"), value).has("path")
				if is_path and kind == "place":
					_say("error", at, "\"%s\" is a path. Here it needs a place with \"at\"." % value)
				elif not is_path and kind == "path":
					_say("error", at, "\"%s\" is a single place. Here it needs one with \"path\"." % value)
		"hearer":
			_heard_by(at, value)
		"who":
			var groups := _names_of(["groups", "sides"])
			_known(at, value, _names_of(["groups", "sides", "people"]), "group, side or person")
			if value is String and groups.has(value) and _people.has(value):
				_say("error", at, "\"%s\" is the name of a person and of a group or side. Give one of them another name." % value)
		"value":
			_known(at, value, _all_values(), "value")
		"ending":
			_known(at, value, _names_of(["won or lost", "endings"]), "ending")
		"music":
			_known(at, value, _names_of(["none", "radio", "music"]), "music")
		"stage":
			_known(at, value, _names_of(["stages"]), "stage")
		"sound_or_all":
			_known(at, value, _names_of(["all", "sounds"]), "sound")
		"person":
			_known(at, value, _people, "person")
		"order", "owner", "size", "ink", "protection":
			_known(at, value, w[kind + "s"], kind)
		"condition":
			var before := _asked_again
			_asked_again = true
			_condition(at, value, 1)
			_asked_again = before
		"anything":
			if not (value is String or value is bool or _is_number(value)):
				_say("error", at, "This has to be true, false, a number or a word.")
		_:
			if kind.contains("|"):
				_known(at, value, _as_set(kind.split("|")), "choice")
			else:
				_known(at, value, _part(kind + "s"), kind.replace("_", " "))


func _blank_fits(blank: String, kind: String) -> bool:
	return blank == kind or kind == "anything" or (kind == "who" and blank in ["group", "side", "person"]) or (kind == "group_or_side" and blank in ["group", "side"]) or (kind == "hearer" and blank in ["side", "seat"]) or (kind in NUMBERS and blank in NUMBERS)


## The one word of a step or condition, or "" after saying what is wrong.
func _word(at: String, entry: Dictionary, among: Dictionary, what: String) -> String:
	var words := entry.keys().filter(func(k): return among.has(k))
	if words.size() == 1:
		return words[0]
	if words.size() > 1:
		_say("error", at, "This has two %ss in one: \"%s\" and \"%s\". Write them one after the other." % [what, words[0], words[1]])
	elif entry.keys().filter(func(k): return k != COMMENT).is_empty():
		if not entry.is_empty() or not _broken:
			_say("error", at, "This %s is empty." % what)
	else:
		var first = entry.keys().filter(func(k): return k != COMMENT)[0]
		_known(at, first, among, what)
	return ""


func _known(at: String, value, among: Dictionary, what: String) -> bool:
	if value is String and among.has(value):
		return true
	if value == null:
		_say("error", at, "The %s is missing here." % what)
	elif not value is String:
		_say("error", at, "This has to be the name of %s %s, not %s.%s" % ["an" if what[0] in "aeiou" else "a", what, JSON.stringify(value).left(60), _allowed(among)])
	else:
		_say("error", at, "There is no %s called \"%s\".%s" % [what, value.left(60), _allowed(among)], _near(value, among))
	return false


## The names to choose from, if they are few enough to read.
func _allowed(among: Dictionary) -> String:
	if among.is_empty() or among.size() > 8:
		return ""
	return " It can be %s." % " or ".join(among.keys().map(func(k): return "\"%s\"" % str(k).left(40)))


func _unknown(at: String, entry: Dictionary, known: Array) -> void:
	for key in entry:
		if not key in known and key != COMMENT:
			var near := _near(str(key), known)
			_say("warning" if near != "" else "note", at, "\"%s\" isn't known here. It is kept but does nothing." % str(key).left(60), near)


func _near(value: String, among) -> String:      # a list, or a Dictionary for its keys
	var best := 0.6
	var near := ""
	# A file full of mistakes gets no more of these hints at some point, or it would hold up the game.
	_compared += among.size()
	if _compared > MOST_COMPARED:
		return ""
	for a in among:
		var s := value.left(60).similarity(str(a))
		if s > best:
			best = s
			near = str(a)
	return near


func _text(at: String, value) -> void:
	if r.stopped:
		return
	if not value is String or value == "":
		_say("error", at, "Text is missing here.")
	elif value.begins_with("@"):
		var key: String = value.substr(1)
		_used[key] = true
		# Many places may name the same text, and there are up to 40 languages with up to 200 values in each. So a text in which nothing
		# was wrong is looked at once. When no more remarks are kept, only a missing text still matters.
		var looked := "%s %s" % [key, _fills_in(at)]
		if _good_texts.has(looked):
			return
		var before := found.size()
		var full: bool = before >= r.MOST_FOUND
		for lang in r.texts if not full else [r.main_language()]:
			if full and not r.texts.has(lang):
				break
			# A player whose language isn't finished yet reads the maker's own instead. So that stops nobody.
			if not r.texts[lang].has(key) or _is(r.texts[lang][key], ""):
				_say("error" if lang == r.main_language() else "warning", at, "The text %s is not in text/%s.json." % [value.left(60), lang], "" if r.texts[lang].has(key) else _near(key, r.texts[lang]))
			else:
				_filled_in(at, r.texts[lang][key])
		if not full and found.size() == before:
			_good_texts[looked] = true
	else:
		_used["text:" + value] = true
		_letters(at, value)
		_filled_in(at, value)


var _in_braces := RegEx.create_from_string("\\{([a-z][a-z0-9_]*)(:time)?\\}")

## The values between { and } in a text.
func _filled_in(at: String, text) -> void:
	if not text is String or not text.contains("{") or found.size() >= r.MOST_FOUND or _filled > MOST_FILLED:
		return
	var fills := _fills_in(at)
	for found in _in_braces.search_all(text.left(r.limit("text_letters", 600))):
		var n: String = found.get_string(1)
		var type = _entry(_all_values(), n).get("type")
		_filled += 1
		if not fills:
			_say("warning", at, "\"%s\" stays as it is here. Values are only filled in during the battle." % found.get_string())
		elif not _all_values().has(n):
			_say("warning", at, "There is no value called \"%s\", so \"%s\" stays as it is." % [n, found.get_string()], _near(n, _all_values().keys()))
		elif type is String and type == "switch":
			_say("warning", at, "\"%s\" is a switch, and that says nothing in a text. Use a number or a word." % n)


func _fills_in(at: String) -> bool:
	return at.get_slice(".", 0).get_slice("[", 0) in ["events", "own_steps", "talks", "goals", "endings", "achievements"]


## Every text of the pack for whoever translates it: key -> what it says in the maker's language. After `check`.
func texts_to_translate() -> Dictionary:
	var own: Dictionary = r.texts.get(r.main_language(), {})
	var out := {}
	for key in own.keys() + _used.keys():
		if key.begins_with("text:"):
			out[key] = key.trim_prefix("text:")
		elif own.get(key) is String:
			out[key] = own[key]
	return out


func _letters(at: String, value) -> void:
	if not value is String:
		_say("error", at, "This has to be text.")
		return
	if value.length() > r.limit("text_letters", 600):
		_say("error", at, "This text has %d letters, at most %d." % [value.length(), r.limit("text_letters", 600)])
	if _hidden.search(value) != null:
		_say("error", at, "This text holds a hidden control character.")


func _person(n: String, among: Dictionary, at: String) -> void:
	var p := _entry(among, n, at)
	if not r.is_name(n):
		_say("error", at, "\"%s\" isn't a name." % n.left(60))
	_unknown(at, p, PEOPLE)
	_text(at + ".name", p.get("name"))
	if p.has("soldier"):
		_yes_no(at + ".soldier", p.soldier)
	if p.has("class"):
		_class(at + ".class", p["class"])
		if not _is(p.get("soldier"), true):
			_say("warning", at + ".class", "This does nothing, because only a soldier is on the field. Add \"soldier\": true.")
	var about: Dictionary = w.parts.people.fields
	for key in ["face", "talking", "noise", "noise_pitch"] + ON_THE_FIELD:
		if not p.has(key) or _not_yet("%s.%s" % [at, key], about[key], key):
			continue
		if about[key].kind == "yes_no":
			_yes_no("%s.%s" % [at, key], p[key])
		elif about[key].kind == "number":
			if not _is_whole(p[key]) or p[key] < about[key].least or p[key] > about[key].most:
				_say("error", "%s.%s" % [at, key], "This is a whole number from %d to %d." % [about[key].least, about[key].most])
		else:
			_known("%s.%s" % [at, key], p[key], w[about[key].kind + "s"], about[key].kind)
		if key in ON_THE_FIELD and not _is(p.get("soldier"), true):
			_say("warning", "%s.%s" % [at, key], "Only somebody with \"soldier\": true has this. Otherwise it does nothing.")
	if _is(p.get("soldier"), true) and p.get("name") is String:
		var names := [p.name]
		if found.size() >= r.MOST_FOUND:
			names = []                  # no more remarks are kept
		elif p.name.begins_with("@"):
			names = r.texts.values().map(func(t): return t.get(p.name.substr(1), ""))
		for name_ in names:
			if name_ is String and name_ != "" and _soldier_name.search(name_) == null:
				_say("warning", at + ".name", "Above a soldier the game shows only letters, digits, spaces, dots, hyphens and apostrophes. \"%s\" appears without the rest." % name_.left(60))
	if p.has("picture"):
		_picture(at, p.picture)
	if p.has("if_dead") and not (p.if_dead is String and p.if_dead in ["nobody", "protected"]):
		if _known(at + ".if_dead", p.if_dead, among, "person") and p.if_dead == n:
			_say("error", at + ".if_dead", "Nobody can stand in for themselves.")


# The unit or unit type that a person is made from: one man, the first of it.
func _class(at: String, value) -> void:
	if not _known(at, value, _units, "unit"):
		return
	if _units[value].get("vehicle", false):
		_say("error", at, "\"%s\" is a vehicle, and a person is a man." % value)
	elif _units[value].get("pair", false):
		_say("error", at, "The first man of \"%s\" never comes alone, so nobody can be one. Choose a unit that begins with somebody else." % value)


func _heard_by(at: String, value) -> void:
	if not (value is String and value == "everyone"):
		_known(at, value, _names_of(["sides", "seats"]), "side or seat")


func _fits(at: String, value: String, to) -> void:
	var v := _entry(_all_values(), value)
	if to is String and (to.begins_with("$") or to.begins_with("=")):
		var kind := _kind_of(at, to)
		var type: String = {"switch": "yes_no", "number": "number", "word": "word"}.get(v.get("type"), "")
		if kind != "" and type != "" and kind != type and not (type == "number" and kind in NUMBERS):
			_say("error", at, "\"%s\" is a %s, and this is a %s." % [value, v.type, kind.replace("yes_no", "switch").replace("_", " ")])
		return
	match v.get("type"):
		"switch":
			if not to is bool:
				_say("error", at, "\"%s\" is a switch, so it is true or false." % value)
		"number":
			if not _is_number(to):
				_say("error", at, "\"%s\" is a number." % value)
			elif (_is_number(v.get("least")) and to < v.least) or (_is_number(v.get("most")) and to > v.most):
				_say("error", at, "%s is outside the limits of \"%s\"." % [str(to), value])
		"word":
			if not _joined.has("of:" + value):
				_joined["of:" + value] = _as_set(v.of if v.get("of") is Array else [])
			_known(at, to, _joined["of:" + value], "word for \"%s\"" % value)


func _a_time(at: String, value) -> bool:
	if _is_time(value):
		return true
	if value == null:
		_say("error", at, "The time is missing here.")
		return false
	_say("error", at, "A time is written as minutes and seconds, like \"2:30\", not %s." % JSON.stringify(value).left(60))
	return false


func _is_time(value) -> bool:
	return value is String and _time.search(value) != null


func _seconds(value: String) -> int:
	return int(value.get_slice(":", 0)) * 60 + int(value.get_slice(":", 1))


func _yes_no(at: String, value) -> void:
	if not value is bool:
		_say("error", at, "This has to be true or false, without quotes.")


func _is_number(value) -> bool:
	return (value is int or value is float) and is_finite(value)


func _is_whole(value) -> bool:
	return _is_number(value) and value == floorf(value)


func _is_point(p) -> bool:
	return p is Array and p.size() == 2 and _is_number(p[0]) and _is_number(p[1]) and maxf(absf(p[0]), absf(p[1])) <= 100000


func _point(at: String, p) -> void:
	if not _is_point(p):
		_say("error", at, "A position is written as [x, z] in metres.")


func _format(data: Dictionary) -> void:
	var f = data.get("format")
	if not _is_whole(f) or f < 1:
		_say("error", "format", "This has to be \"format\": 1.")
	elif f > 1:
		_say("error", "format", "This file needs a newer Scenario Box.")


# What only matters to those who share a pack or get it: the version of the Box it was made with, pages on Nexus Mods, and what is new.
func _sharing() -> void:
	if r.pack.has("needs_box") and not _versions.is_good(r.pack.needs_box):
		_say("warning", "needs_box", "This should be the version of The Scenario Box it was made with, such as \"0.1\".")
	var pages := _dict(r.pack, "pages", "pages")
	for id in pages:
		if not _is_whole(pages[id]) or pages[id] < 1 or pages[id] > 9999999:
			_say("warning", "pages." + str(id), "This should be the number at the end of the mod's address on Nexus Mods.")
	var changes := _dict(r.pack, "changes", "changes")
	if changes.size() > 200:
		_say("warning", "changes", "There are %d entries, and players only see those of 200." % changes.size())
	for version in changes.keys().slice(0, 200):
		if not _versions.is_good(version):
			_say("warning", "changes." + str(version), "Each entry is called like the version, such as \"1.1\".")
		# Never a reason not to play it.
		var text = changes[version]
		if not text is String or text == "":
			_say("warning", "changes." + str(version), "Text is missing here.")
		elif text.begins_with("@"):
			_used[text.substr(1)] = true
			if not r.texts.get(r.language, {}).has(text.substr(1)):
				_say("warning", "changes." + str(version), "The text %s is not in text/%s.json." % [text.left(60), r.language])
		elif text.length() > r.limit("text_letters", 600):
			_say("warning", "changes." + str(version), "This text has %d letters, and players only see the first %d." % [text.length(), r.limit("text_letters", 600)])


func _too_many(part: String) -> bool:
	if _part(part).size() <= r.limit(part, 1000):
		return false
	_say("error", part, "There are %d %s, at most %d." % [_part(part).size(), part, r.limit(part, 1000)])
	return true


# --- Reading what may have any shape

var _broken := false        # the last _as_entry got something that isn't an entry, and said so
var _complained := {}
var _compared := 0          # names compared for "Did you mean"

func _part(name: String) -> Dictionary:
	return _dict(_s, name, name)


func _dict(from: Dictionary, key: String, at: String) -> Dictionary:
	if not from.has(key):
		return {}
	if from[key] is Dictionary:
		return from[key]
	_once(at, "This has to be entries with names, inside { }.")
	return {}


func _entry(from: Dictionary, key, at := "") -> Dictionary:
	if from.get(key) is Dictionary:
		return from[key]
	if at != "":
		_once(at, "This has to be an entry with { }.")
	return {}


func _as_entry(value, at: String) -> Dictionary:
	_broken = not value is Dictionary
	if _broken:
		_say("error", at, "This has to be an entry with { }.")
		return {}
	return value


func _list(value, at: String) -> Array:
	if value is Array:
		return value
	_once(at, "This has to be a list, inside [ ].")
	return []


func _once(at: String, text: String) -> void:
	if not _complained.has(_file + at + text):
		_complained[_file + at + text] = true
		_say("error", at, text)


func _all_values() -> Dictionary:
	return _names_of(["values", "remember", "difficulty"])


## Every entry of these parts together. Only for looking things up, because it is kept.
func _names_of(parts: Array) -> Dictionary:
	var key := "+".join(parts)
	if not _joined.has(key):
		var all := {}
		for part in parts:
			match part:
				"people":
					all.merge(_people)
				"remember":
					all.merge(_remember)
				"difficulty":
					all["difficulty"] = r.difficulty_value()
				"briefing or battle", "won or lost":
					all.merge(_as_set(part.split(" or ")))
				"none", "all", "radio":
					all[part] = true
				"stages":
					all.merge(_as_set(_s.stages.slice(0, r.limit("stages", 100)) if _s.get("stages") is Array else []))
				_:
					all.merge(_part(part))
		_joined[key] = all
	return _joined[key]


func _both_of(a: Dictionary, b: Dictionary) -> Dictionary:
	var all := a.duplicate()
	all.merge(b)
	return all


# What two campaigns that share a scenario both remember, because it has to run in either.
func _both(a: Dictionary, b: Dictionary) -> Dictionary:
	var both := {}
	for k in a:
		if b.has(k):
			both[k] = a[k]
	return both


func _as_set(list) -> Dictionary:
	var all := {}
	for x in list:
		all[x] = true
	return all


func _say(level: String, at: String, text: String, near := "", goes_on := false) -> void:
	if _quiet:
		return
	var before: int = r.found.size()
	r.say(level, _file, at, text, near, goes_on)
	if r.found.size() > before and at.contains("["):       # the same way of naming a spot as in script.gd
		r.found.back()["spot"] = at.replace("[", ".").replace("]", "")


# Town names are the only texts on a map, and map_check.gd doesn't know the pack's texts.
func _town_names(map: Dictionary) -> void:
	var country = map.get("country")
	var towns = country.get("towns") if country is Dictionary else null
	if not towns is Dictionary or towns.size() > r.limit("towns", 25):
		return
	for id in towns:
		var town = towns[id]
		if town is Dictionary and town.get("name") is String and town.name.begins_with("@"):
			_text("map.country.towns.%s.name" % str(id).left(60), town.name)


# What map_check.gd found. It keeps the id and the spot, so that the editor can show it on the map.
func _put_down(level: String, f: Dictionary) -> void:
	var before: int = r.found.size()
	_say(level, f.where, f.text, f.get("near", ""))
	if r.found.size() > before:
		for key in ["id", "at"]:
			if f.has(key):
				r.found.back()[key] = f[key]


# Comparing two values of different types is an error in this language.
static func _is(a, b) -> bool:
	return typeof(a) == typeof(b) and a == b
