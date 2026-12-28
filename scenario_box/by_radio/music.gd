extends Node
## Hands the music of a mission to Radio, which leads it with the same queue as music.gd. Same functions as there.
##
## It remembers what was asked and when. So a Radio that comes later, or comes back, is told all of it and goes on where the music
## would be by then. Whether the player hears it is between them and Radio.

signal moved                         # in every frame in which something plays, and once when it is over

const FADE := 2.0
const LONGEST_FADE := 60.0
const MOST_TOLD := 300                # a mission may ask for the next track again and again

var radio: RefCounted                # game/radio.gd
var sound: Node:                     # by_radio/sound.gd
	set(value):
		sound = value
		sound.all_gone.connect(end)
## (lists, by_radio/music.gd's own way to ask) -> what Radio's `take_over` gives, or null. Whoever asks the player for more than the
## music, such as to hide the radio, sets this. Otherwise it is asked for here.
var take := Callable()
## For the editor: it is the maker who listens, so nobody is asked.
var is_test := false
var title := ""                      # the player reads this in the question
var key := ""                        # by this Radio remembers the answer

var _all := {}                       # the scenario's part `music`
var _streams := Callable()
var _with: RefCounted                # Radio's object for our music
var _told := []                      # [message, when it was asked in ms of the computer's clock], since the music that plays now began
var _own := ""                       # the piece that `play` began and that still plays, since when
var _own_since := 0
var _plays := false                  # as `moved` told it last


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if radio != null:
		radio.came.connect(_ask_radio)
		radio.went.connect(func() -> void: _with = null)


func _exit_tree() -> void:
	end()


func begin(music: Variant, the_streams: Callable, _lengths := Callable()) -> void:
	end()
	_all = music if music is Dictionary else {}
	_streams = the_streams
	_ask_radio()


## What belongs to no message: the briefing and the closing screen. "" for silence.
func play(music: String, fade := FADE) -> void:
	if music != _own or _own == "":
		_own_since = Time.get_ticks_msec()
	_own = music
	_told.clear()
	_tell({"m": "music_loudness", "loudness": 100.0, "fade": fade})
	_tell({"m": "music", "music": music, "fade": fade, "seed": randi() % 1000000})


## `music`, `next_track` or `music_loudness`, see docs/messages.md. With `gone` it was asked that many seconds ago.
func hear(message: Dictionary) -> void:
	if message.get("m") == "music" and not message.has("gone") and _own != "":
		# Everybody mixed it for themselves while they read the briefing. From now on it is the same for all.
		if message.get("music") == _own and is_same(_table(_all.get(_own)).get("shuffle"), true):
			_tell({"m": "music", "music": "", "fade": message.get("fade")})
			_own = ""
		elif message.get("music") != _own:
			_own = ""
	_tell(message)


func began_before(music: String) -> float:
	return (Time.get_ticks_msec() - _own_since) / 1000.0 if music != "" and music == _own else 0.0


## Silence, at once.
func let_go() -> void:
	_told.clear()
	_own = ""
	if _with != null:
		_with.stop({"fade": 0.0})


## The radio is the player's again.
func end() -> void:
	_told.clear()
	_own = ""
	var before := _with
	_with = null
	if before != null:
		before.end()


func changed(entry: Dictionary) -> void:
	var name_: String = now().get("name", "")
	if name_ != "":
		_all[name_] = entry
		_with.change_list(name_, _list_of(entry))


func to_the_change(track: int, seconds := 4.0) -> void:
	if _with != null:
		_with.near_end(track, seconds)


## What plays, for whoever wants to show it: {} or {name, file, song, at, long, rests}. `song`: its place in the entry's `files`.
func now() -> Dictionary:
	var there: Dictionary = _with.playing() if _with != null else {}
	if there.is_empty():
		return {}
	var files := _files_of(_all.get(there.list))
	return {"name": there.list, "file": files[there.song] if there.song < files.size() else "", "song": there.song, "at": there.at, "long": there.seconds, "rests": there.get("rests", 0.0)}


func _process(_seconds: float) -> void:
	var plays := not now().is_empty()
	if plays or _plays:
		_plays = plays
		moved.emit()


# --- Radio's side ---------------------------------------------------------------------------------------

func _ask_radio() -> void:
	var there: RefCounted = radio.now() if radio != null else null
	if there == null or _all.is_empty() or not _streams.is_valid():
		return
	var lists := {}
	for name_ in _all:
		lists[name_] = _list_of(_table(_all[name_]))
	_with = take.call(lists) if take.is_valid() else there.take_over({"title": title if title != "" else "The Scenario Box", "key": key, "test": is_test, "lists": lists})
	for one in _told:
		_hand_over(one[0], (Time.get_ticks_msec() - one[1]) / 1000.0 + _number(one[0].get("gone"), 0.0))


func _tell(message: Dictionary) -> void:
	# What came before music that begins at once doesn't matter any more, apart from how loud it is.
	if message.get("m") == "music" and message.get("after") != true and message.get("back") != true:
		_told = _told.filter(func(one: Array) -> bool: return one[0].get("m") == "music_loudness")
	if message.get("m") == "music_loudness":
		_told = _told.filter(func(one: Array) -> bool: return one[0].get("m") != "music_loudness")
	if _told.size() >= MOST_TOLD:
		_told.remove_at(1)
	_told.append([message, Time.get_ticks_msec()])
	if _with != null:
		_hand_over(message, _number(message.get("gone"), -1.0))


func _hand_over(message: Dictionary, gone: float) -> void:
	if _with == null:
		return
	var how := {"fade": clampf(_number(message.get("fade"), FADE), 0.0, LONGEST_FADE)}
	if gone >= 0.0:
		how["gone"] = gone
	match message.get("m"):
		"music":
			var music := str(message.get("music", ""))
			if not _all.has(music):
				_with.stop(how)
				return
			how.merge({"after": message.get("after") == true, "back": message.get("back") == true, "seed": int(_number(message.get("seed"), 0.0)), "turn": maxi(int(_number(message.get("turn"), 0.0)), 0)})
			_with.play(music, how)
		"next_track":
			_with.next(how)
		"music_loudness":
			_with.set_loudness(_number(message.get("loudness"), 100.0) / 100.0, how)


# An entry of the scenario as Radio wants a list. A file that isn't there keeps its place, so that the others play in the order that everybody hears.
func _list_of(entry: Dictionary) -> Dictionary:
	var there: RefCounted = radio.now()
	var songs := []
	for file in _files_of(entry):
		var one: Variant = _streams.call(file)
		songs.append(one.of(there) if one != null else there.load_bytes(func() -> PackedByteArray: return PackedByteArray()))
	return {"songs": songs, "shuffle": is_same(entry.get("shuffle"), true), "once": is_same(entry.get("once"), true), "loudness": clampf(_number(entry.get("loudness"), 100.0), 1.0, 100.0) / 100.0,
		"fade": _time(entry.get("fade")), "pause": _time(entry.get("pause"))}


static func _files_of(entry: Variant) -> Array:
	if not entry is Dictionary:
		return []
	var some: Variant = entry.get("files")
	return (some if some is Array else [entry.get("file")]).filter(func(f: Variant) -> bool: return f is String and f != "").slice(0, 20)


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _number(value: Variant, usual: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else usual


static func _time(value: Variant) -> float:
	if not value is String or value.get_slice_count(":") != 2:
		return 0.0
	return clampf(value.get_slice(":", 0).to_float() * 60.0 + value.get_slice(":", 1).to_float(), 0.0, 3600.0)
