extends Node
## Hands lines, noises and our own tones to Radio. Same functions as sound.gd, and silent as long as there is no Radio: then nothing
## waits for a sound that never comes, and whoever talks is read.
##
## How loud everything is belongs to the player's settings in Radio.

signal line_over                     # a recording has reached its end by itself, or can't be heard
signal all_gone                      # `let_go`, for the music

const USUAL := {"voices": 100.0, "noises": 100.0, "music": 100.0, "sounds": 100.0, "signals": 100.0}
const LEAST_LEFT := 0.05             # seconds. Less than that isn't begun

var radio: RefCounted                # game/radio.gd
## From 0 to 100, of what the player has set in Radio. For the editor, which plays a file as loud as its entry says.
var volumes := USUAL.duplicate()
var subtitles := true

var _voice: RefCounted               # what Radio plays
var _from := 0.0                     # where the maker cut its file
var _begins := 0.0                   # how far into it this one begins
var _noise := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if radio != null:
		radio.went.connect(_line_is_over)


func _exit_tree() -> void:
	let_go()


func use(values: Dictionary) -> void:
	volumes = USUAL.duplicate()
	if values.get("subtitles") is bool:
		subtitles = values.subtitles


## Whether the player hears any of it: "voices", "noises", "music", "sounds" or "signals".
func is_on(what: String) -> bool:
	var there := _radio()
	return there != null and volumes[what] > 0.0 and there.volume(what) > 0.0


func say_line(what: RefCounted, by := "near", from := 0.0, with_battle := true) -> bool:
	stop_line()
	var there := _radio()
	if there == null or what == null or from >= what.seconds() - LEAST_LEFT:
		return false
	return _say(there, what, {"by": "radio" if by == "radio" else "near", "from": maxf(from, 0.0), "pauses": with_battle, "loudness": volumes.voices / 100.0})


func say_noises(what: RefCounted, by := "near", with_battle := true, from := 0.0) -> bool:
	stop_line()
	if what == null or not is_on("noises"):
		return false
	var there := _radio()
	_noise = _say(there, what, {"by": by if by in ["radio", "shout", "thought"] else "near", "from": maxf(from, 0.0), "pauses": with_battle})
	return _noise


func _say(there: RefCounted, what: RefCounted, how: Dictionary) -> bool:
	var ready: RefCounted = what.of(there)
	if ready == null:
		return false
	var said: RefCounted = there.say(ready, how)
	if said == null or not said.is_playing():
		return false
	_voice = said
	_from = what.how.get("from", 0.0)
	_begins = how.from
	said.finished.connect(func() -> void:
		if _voice == said:
			_line_is_over())
	return true


func is_noise() -> bool:
	return _voice != null and _noise


func stop_line() -> void:
	var before := _voice
	_voice = null
	_noise = false
	if before != null:
		before.stop()


func is_talking() -> bool:
	return _voice != null


## In seconds of the file, or -1. While Radio still reads it, that is where it is going to begin.
func voice_at() -> float:
	return maxf(_voice.at(), _begins) + _from if _voice != null else -1.0


func step(battle_time: float) -> void:
	var there := _radio()
	if there != null:
		there.clock(battle_time)


func length_of(what: RefCounted) -> float:
	return what.seconds()


func signal_with(what: RefCounted, urgent := false) -> void:
	var there := _radio()
	if there != null and what != null:
		there.chime(what.kind, urgent)


func let_go() -> void:
	stop_line()
	all_gone.emit()


func _line_is_over() -> void:
	if _voice != null:
		stop_line()
		line_over.emit()


func _radio() -> RefCounted:
	return radio.now() if radio != null else null
