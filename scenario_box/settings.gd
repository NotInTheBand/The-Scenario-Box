extends RefCounted
## What the player has set: how our screens look and how long they give. In a file of our own, so it stays when the mod
## is updated. Nobody else keeps settings: a new one gets a line in KNOWN, and a row in screens/options.gd.

signal changed(key: String)

const FILE := "user://scenario_box/settings.json"
const MOST := 64 * 1024               # bytes of the file

## Every setting: what it is at first, and what it may be, as a list in `of` or from `least` to `most`. A list holds up to `words` names.
const KNOWN := {
	"text_size": {"first": 100, "of": [100, 115, 130, 150]},          # percent
	"contrast": {"first": false},
	"side_shapes": {"first": false},                                  # signs of enemies differ from ours by their shape, too
	"calm": {"first": false},                                         # nothing fades, glides or types itself
	"pictures": {"first": true},                                      # our drawn pictures. false brings back how everything looked before them
	"language": {"first": "auto", "code": true},                      # "auto" is the game's, or the name of a file in text/
	"reading": {"first": 100, "of": [100, 150, 200, 300]},            # percent of the time for lines and questions
	"difficulty": {"first": "normal", "of": ["easy", "normal", "hard"]},      # picked last, beside Play
	"voices": {"first": 100, "least": 0, "most": 100},                # percent
	"noises": {"first": 60, "least": 0, "most": 100},                 # talking without words, in scenarios that have it
	"music": {"first": 70, "least": 0, "most": 100},
	"sounds": {"first": 80, "least": 0, "most": 100},                 # rain, sirens and other sounds around
	"hear_from": {"first": true},                                     # from one's own character with marks around them, in missions that have it
	"signals": {"first": 25, "least": 0, "most": 100},                # our own short tones for goals and questions
	"subtitles": {"first": true},
	"map_look": {"first": "game", "of": ["game", "drawing", "field"]},          # how the editor draws the land. Its own switch is below the map
	"map_beside": {"first": false},                                   # the flat map beside the 3D view, where the window is wide enough. Its switch is below the map
	"eye_first_steps": {"first": true},                               # Gods Eye View still shows what to try first
	"eye_lobby": {"first": false},                                    # the last lobby was opened with it, so the next one is, too
	"eye_solo_two": {"first": false},                                 # DefiladeSE was on "always two" before the player chose Gods Eye View
	"eye_favourites": {"first": [], "words": 24},                     # units that stand first there: at most this many short names
	"eye_window": {"first": [], "numbers": 5},                         # where its second window was: x, y, width, height, and 1 if it was maximized
	"together": {"first": true},                                      # playing together. Off: nothing of ours touches the game's lobby
	"eye_fewer": {"first": false},                                     # from above, men far away are animated less often
	"eye_key": {"first": "auto", "of": ["auto", "F5", "F7", "F10", "Insert", "Home"]},     # into Gods Eye View and out of it. "auto": one that no other mod has
}

var file := FILE
var writer: GDScript                  # format/writer.gd

var _has := {}


## False if there was no file, or one that can't be read. Then everything is as at first.
func open() -> bool:
	_has = {}
	if not FileAccess.file_exists(file):
		return false
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null or f.get_length() > MOST:
		return false
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not json.data is Dictionary:
		return false
	for key in KNOWN:
		if json.data.has(key) and is_good(key, json.data[key]):
			_has[key] = _made(key, json.data[key])
	return true


func value(key: String):
	return _has.get(key, KNOWN[key].first)


## False if it isn't one of the values it may have, or couldn't be written. In the second case it holds until the game closes.
func put(key: String, to) -> bool:
	if not is_good(key, to):
		return false
	to = _made(key, to)
	if value(key) == to:
		return true
	_has[key] = to
	var good: bool = writer != null and writer.new().save(file, _has)
	changed.emit(key)
	return good


static func is_good(key: String, to) -> bool:
	if not KNOWN.has(key):
		return false
	var known: Dictionary = KNOWN[key]
	if known.first is bool:
		return to is bool
	if known.has("code"):
		return to is String and to.length() <= 12 and RegEx.create_from_string("^[a-z][a-z0-9_]*\\z").search(to) != null
	if known.has("numbers"):
		return to is Array and to.size() in [0, known.numbers] and to.all(func(n) -> bool: return (n is int or n is float) and absf(n) <= 100000.0 and n == floorf(n))
	if known.first is Array:
		return to is Array and to.size() <= known.words and to.all(func(w) -> bool: return w is String and w.length() <= 60)
	if known.first is String:
		return to is String and to in known.of
	if not (to is int or to is float) or to != floorf(to):
		return false
	return int(to) in known.of if known.has("of") else to >= known.least and to <= known.most


# Numbers come back from the file as float.
static func _made(key: String, to):
	if KNOWN[key].has("numbers"):
		return to.map(func(n) -> int: return int(n))
	return int(to) if KNOWN[key].first is int else to
