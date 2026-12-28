extends Node
## Hands the music of a mission to Radio, which leads it with the same queue as screens/music.gd. Same functions as there.
##
## steer.gd holds the radio for the mission: it asks the player, hands on what the story wants, and tells a Radio that comes later all
## of it, so that the music is where it would be by then. In a battle that one is given to us as `steer`. In the editor, where the
## maker listens to a queue or a dry run, we make one of our own, and nobody is asked.

signal moved                         # in every frame in which something plays, and once when it is over

const FADE := 2.0

var radio: RefCounted                # game/radio.gd
var sound: Node:                     # by_radio/sound.gd
	set(value):
		sound = value
		sound.all_gone.connect(end)
var steer: RefCounted                # steer.gd of a battle, which begins and ends it by itself
var new_steer := Callable()          # gives one for the editor

var _all := {}                       # the scenario's part `music`
var _own := ""                       # the piece that `play` began and that still plays, since when (the computer's clock, in ms)
var _own_since := 0
var _is_ours := false                # we have made `steer`
var _goes_to := []                   # [track, seconds]: what `to_the_change` still has to do
var _plays := false                  # as `moved` told it last


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if radio != null:
		radio.came.connect(_use_radio)
		radio.went.connect(_use_radio)


func _exit_tree() -> void:
	end()


## `music`: the scenario's part. `the_streams`: (file) -> what by_radio/media.gd gives for it.
func begin(music: Variant, the_streams: Callable, _lengths := Callable()) -> void:
	end()
	_all = music if music is Dictionary else {}
	_is_ours = steer == null or _is_ours
	if not _is_ours:
		return
	steer = new_steer.call()
	_use_radio()
	steer.begin({"testing": true, "data": {"music": _all},
		"sound_bytes": func(file: String) -> Callable:
			var one: RefCounted = the_streams.call(file)
			return one.read if one != null else func() -> PackedByteArray: return PackedByteArray(),
		"sound_clip": func(file: String) -> Dictionary:
			var one: RefCounted = the_streams.call(file)
			return one.how if one != null else {}}, "")


## What belongs to no message: the briefing and the closing screen. "" for silence.
func play(music: String, fade := FADE) -> void:
	if music != _own:
		_own_since = Time.get_ticks_msec()
	_own = music
	steer.hear({"m": "music_loudness", "loudness": 100.0, "fade": fade})
	steer.play(music, fade)


## `music`, `next_track` or `music_loudness`, see docs/messages.md. With `gone` it was asked that many seconds ago.
func hear(message: Dictionary) -> void:
	_goes_to = []
	if message.get("m") == "music" and not message.has("gone") and _own != "":
		# Everybody mixed it for themselves while they read the briefing. From now on it is the same for all.
		var mixed: bool = _all.get(_own) is Dictionary and is_same(_all[_own].get("shuffle"), true)
		if message.get("music") == _own and mixed:
			steer.hear({"m": "music", "music": "", "fade": message.get("fade", FADE)})
		if message.get("music") != _own or mixed:
			_own = ""
	steer.hear(message)


## How many seconds ago the piece `music` began here, if it went on from the briefing into the battle. Otherwise 0.
func began_before(music: String) -> float:
	return (Time.get_ticks_msec() - _own_since) / 1000.0 if music != "" and music == _own else 0.0


## Silence, at once.
func let_go() -> void:
	_own = ""
	if steer != null:
		steer.hear({"m": "music", "music": "", "fade": 0.0})


## Nothing of ours plays any more. The radio is the player's again, unless a battle still holds it.
func end() -> void:
	_own = ""
	_goes_to = []
	if steer != null and _is_ours:
		steer.over()
		steer = null


## What the maker does to the entry that plays is heard at once.
func changed(entry: Dictionary) -> void:
	var name_: String = now().get("name", "")
	if name_ != "":
		_all[name_] = entry
		steer.change(name_, entry)


## Plays from a few seconds before a track gives way to the next.
func to_the_change(track: int, seconds := 4.0) -> void:
	# Radio may still be reading what was just begun. Then it goes there as soon as something plays.
	_goes_to = [] if steer == null or steer.take == null or steer.take.near_end(track, seconds) else [track, seconds]


## What plays, for whoever wants to show it: {} or {name, file, song, i, at, long, rests}. `song`: its place in the entry's `files`, `i` in the order they play now.
func now() -> Dictionary:
	var there: Dictionary = steer.take.playing(true) if steer != null and steer.take != null else {}
	if there.is_empty() or not _all.has(there.list):
		return {}
	var files: Array = steer.files_of(_all[there.list])
	return {"name": there.list, "file": files[there.song] if there.song < files.size() else "", "song": there.song, "i": there.place, "at": there.at, "long": there.seconds, "rests": there.rests}


## Whether anything of this entry can be heard here. Radio may still be reading it.
func can_play(entry: Variant) -> bool:
	return steer != null and steer.take != null and not steer.files_of(entry).is_empty()


func _process(seconds: float) -> void:
	if steer != null and _is_ours:
		steer.tick(seconds)
	var plays := not now().is_empty()
	if plays and not _goes_to.is_empty():
		to_the_change(_goes_to[0], _goes_to[1])
	if plays or _plays:
		_plays = plays
		moved.emit()


func _use_radio() -> void:
	if steer != null and _is_ours:
		steer.use(radio.now() if radio != null else null)
