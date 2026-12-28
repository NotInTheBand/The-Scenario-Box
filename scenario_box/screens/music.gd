extends Node
## Leads the music of a scenario: hears what the story asks for, lets the queue say which track comes when (music_queue.gd),
## and has sound.gd play it. Works by the sound's own clock, so music goes on in a pause.

signal moved                         # in every frame in which something plays, and once when it is over

const FADE := 2.0
const LONGEST_FADE := 60.0
const LATE_FADE := 1.0               # for somebody who comes later. The maker's fades still count for when the tracks change

var queue: RefCounted
var sound: Node
var stream_of := Callable()          # (file) -> AudioStream or null

var _let_gone := 0                   # the sound's own count
var _own := ""                       # the piece that `play` began and that still plays, since when (the computer's clock, in ms)
var _own_since := 0
var _past := []                      # what was asked before this player came, oldest first


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## `music`: the scenario's part. Nothing plays yet.
## `lengths`: (file) -> seconds, if somebody knows them without making the sound.
func begin(music: Variant, the_streams: Callable, lengths := Callable()) -> void:
	_past.clear()
	queue = queue.get_script().new()
	queue.all = music if music is Dictionary else {}
	stream_of = the_streams
	queue.length = lengths if lengths.is_valid() else func(file: String) -> float:
		var stream := _stream(file)
		return sound.length_of(stream) if stream != null else 0.0


## What belongs to no message: the briefing and the closing screen. "" for silence.
func play(music: String, fade := FADE) -> void:
	_past.clear()
	sound.music_level(1.0, fade)
	if music != queue.now.get("name", ""):
		_own_since = Time.get_ticks_msec()
	_own = music
	_ask({"m": "music", "music": music, "fade": fade, "seed": randi() % 1000000})


## `music`, `next_track` or `music_loudness`, see docs/messages.md. With `gone` it was asked that many seconds ago: then all
## of those are gone through without a sound first, and what would play now begins where it would be.
func hear(message: Dictionary) -> void:
	if message.has("gone"):
		_past.append(message)
		return
	_catch_up()
	if message.get("m") == "music" and _own != "":
		# Everybody mixed it for themselves while they read the briefing. From now on it is the same for all.
		if message.get("music") == _own and queue.now.get("shuffle", false):
			queue.play("")
		if message.get("music") != _own or queue.now.is_empty():
			_own = ""
	_ask(message)


## How many seconds ago the piece `music` began here, if it went on from the briefing into the battle. Otherwise 0.
func began_before(music: String) -> float:
	return (Time.get_ticks_msec() - _own_since) / 1000.0 if music != "" and music == _own else 0.0


func let_go() -> void:
	_past.clear()
	queue.play("")


## What the maker does to the entry that plays is heard at once.
func changed(entry: Dictionary) -> void:
	if queue.now.is_empty():
		return
	var before: float = queue.now.loudness
	var other: bool = queue.changed(entry)
	if not queue.now.is_empty():
		queue.now.loudness = _loudness(entry)
	if other:
		queue.fade = 0.2
		_bring()
	elif not queue.is_silent():
		sound.music_turns(queue.turns_round())
		if queue.now.loudness != before:
			sound.music_loudness(queue.now.loudness, 0.1)


static func _loudness(entry: Dictionary) -> float:
	return clampf(_number(entry.get("loudness"), 100.0), 1.0, 100.0)


## Plays from a few seconds before a track gives way to the next.
func to_the_change(track: int, seconds := 4.0) -> void:
	queue.to_the_change(track, seconds)
	queue.fade = 0.2
	if not queue.now.is_empty():
		_bring()


## What plays, for whoever wants to show it: {} or {name, file, at, long, ...}.
func now() -> Dictionary:
	return queue.now


## Whether anything of this entry, which was just begun, can be heard here.
func can_play(_entry: Variant) -> bool:
	return not queue.now.is_empty()


func _process(seconds: float) -> void:
	_catch_up()
	if queue.now.is_empty():
		return
	if sound.let_gone != _let_gone and not queue.is_silent():
		queue.play("")                       # somebody stopped all of it
		moved.emit()
		return
	var changed := false
	if queue.is_silent():
		changed = queue.pass_by(seconds)
	else:
		var at: float = sound.music_at()
		queue.now.at = at if at >= 0.0 else queue.now.long
		changed = queue.pass_by(0.0)
	if changed:
		_bring()
	moved.emit()


func _ask(message: Dictionary) -> void:
	var fade := clampf(_number(message.get("fade"), FADE), 0.0, LONGEST_FADE)
	var before: Dictionary = queue.now
	if _do(message, queue, fade) and not _goes_on(before):
		_bring()
	sound.music_turns(queue.turns_round())      # something may wait for its end now


func _do(message: Dictionary, on: RefCounted, fade: float) -> bool:
	match message.get("m"):
		"music":
			return on.play(str(message.get("music", "")), int(_number(message.get("seed"), 0.0)), fade, message.get("after") == true, message.get("back") == true, maxi(int(_number(message.get("turn"), 0.0)), 0))
		"next_track":
			return on.next(fade)
		"music_loudness":
			sound.music_level(_number(message.get("loudness"), 100.0) / 100.0, fade)
	return false


# The queue goes on in the file that plays, with another entry.
func _goes_on(before: Dictionary) -> bool:
	var after: Dictionary = queue.now
	if before.is_empty() or after.is_empty() or before.name == after.name or after.at != before.at or before.file != after.file or sound.music_now() != after.file:
		return false
	after.at = maxf(sound.music_at(), 0.0)
	sound.music_loudness(after.loudness, queue.fade)
	return true


func _bring() -> void:
	_let_gone = sound.let_gone
	var one: Dictionary = queue.now
	if queue.is_silent():
		sound.play_music(null, "", 100.0, false, queue.fade)
	else:
		sound.play_music(_stream(one.file), one.file, one.loudness, queue.turns_round(), queue.fade, one.at, queue.goes_on_later())


func _catch_up() -> void:
	if _past.is_empty():
		return
	var made: RefCounted = queue.get_script().new()
	made.all = queue.all
	made.length = queue.length
	var ago := -1.0
	for message: Dictionary in _past:
		var gone := clampf(_number(message.gone, 0.0), 0.0, 360000.0)
		if ago > gone:
			made.pass_by(ago - gone)
		ago = gone
		if message.get("m") == "music_loudness":
			sound.music_level(_number(message.get("loudness"), 100.0) / 100.0, LATE_FADE)
		else:
			_do(message, made, clampf(_number(message.get("fade"), FADE), 0.0, LONGEST_FADE))
	made.pass_by(maxf(ago, 0.0))
	_past.clear()
	var before: Dictionary = queue.now
	queue = made
	# The whole picture can come to somebody who has heard it all along.
	if not made.is_silent() and not before.is_empty() and before.name == made.now.name and before.file == made.now.file and sound.music_now() == before.file:
		made.now.at = maxf(sound.music_at(), 0.0)
		sound.music_turns(made.turns_round())
		return
	made.fade = LATE_FADE
	_bring()


func _stream(file: Variant) -> AudioStream:
	return stream_of.call(file) as AudioStream if file is String and file != "" and stream_of.is_valid() else null


static func _number(value: Variant, usual: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else usual
