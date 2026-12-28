extends Node
## Lets the maker hear a dry run while it plays at its usual speed: the lines, the music and the sounds around, as the triggers
## bring them. How loud a sound at a place is goes by what the map shows, as if one looked down from there.
##
## It keeps nothing of its own. Whenever it begins, also after a jump in time, it asks the story what goes on, like a player who
## comes later, and everything is where it would be by then.

const HIGH := 0.25               # of the metres that the map shows from top to bottom: how high up one seems to be

var window: CanvasLayer
var dry: Control

var _told := false               # once for each window is enough, whoever only reads along needs no sound
var _run: RefCounted             # the one that is heard
var _around: Node
var _effects: RefCounted         # stands before it, for sounds with a kind
var _music: Node
var _ears := []                  # what the player's side hears
var _next_look := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func let_go() -> void:
	if _run == null:
		return
	_run.listener = Callable()
	_run = null
	_around.let_go()
	_effects.let_go()
	_music.let_go()
	window.sound.let_go()


func _process(_seconds: float) -> void:
	var heard: RefCounted = dry.run if dry.on and dry.playing and dry.speed == 1 and dry.is_visible_in_tree() else null
	if heard != _run:
		let_go()
		if heard != null:
			_begin(heard)
	if _run == null:
		return
	_around.step(_run.t)
	_effects.step(_run.t)
	if _run.t >= _next_look:
		_next_look = _run.t + _around.EVERY
		for message in _run.engine.sounds_that_go_on():
			_effects.move(_with_spot(message))


func _begin(heard: RefCounted) -> void:
	window._mission_sheet.media.hush()
	var sound: Node = window.sound
	sound.let_go()
	if not _told:
		_told = true
		window.heard.wanted()
	sound.use(sound.USUAL)      # as loud beside each other as for a player
	if _around == null:
		_around = window.heard.around(sound)
		_around.ear = _ear
		_effects = window.late.call("screens/effects.gd").new()
		_effects.around = _around
		_effects.ear = _ear
		_effects.kinds = window.mission.words.get("sound_kinds", {}).get("of", {})
		add_child(_around)
		_music = window.heard.music(sound)
		add_child(_music)
	_run = heard
	_next_look = 0.0
	var led: Array = window.mission.led_by_players()
	var seats: Dictionary = _table(_run.s.get("seats"))
	_ears = ["everyone"] + led.slice(0, 1)
	_ears.append_array(seats.keys().filter(func(n: String) -> bool: return _table(seats[n]).get("side") in _ears))
	_around.step(_run.t)
	_effects.step(_run.t)
	_music.begin(_run.s.get("music"), _stream)
	for message in _run.engine.picture():
		_hear(message)
	_run.listener = _hear


func _hear(message: Dictionary) -> void:
	if not message.get("to", "everyone") in _ears:
		return
	match message.m:
		"sound":
			var entry := _table(_table(_run.s.get("sounds")).get(message.sound))
			var files: Array = entry.files if entry.get("files") is Array else [entry.get("file")]
			var streams := files.map(_stream)
			_effects.play(_with_spot(message), entry, streams, streams.map(func(one: RefCounted) -> float: return window.sound.length_of(one) if one != null else 0.0))
		"sound_end":
			_effects.end(message)
		"music", "next_track", "music_loudness":
			_music.hear(message)
		"line":
			_say(message)


# A line that has begun before, such as after a pause, goes on from there.
func _say(message: Dictionary) -> void:
	var lines: Variant = _table(window.mission.entry("talks." + str(message.talk))).get("lines")
	var i := int(message.line) - 1
	if not lines is Array or i < 0 or i >= lines.size() or not lines[i] is Dictionary:
		return
	var line: Dictionary = lines[i]
	var talking: RefCounted = window._mission_sheet.talking
	var stream := _stream(line.get("voice")) if talking.is_used(line) else null
	if stream != null:
		var gone: float = window.sound.length_of(stream) - float(message.seconds)
		window.sound.say_line(stream, str(message.get("by", "radio")), gone if gone > 0.5 else 0.0, false)
	elif talking.has_noises(line):
		talking.play(line, window.look.plain(window.mission.read(line.get("say", "")), 600), message.seconds + message.get("gone", 0.0), message.get("gone", 0.0))


# Where on the map it is now. Also a place that goes along with somebody.
func _with_spot(message: Dictionary) -> Dictionary:
	if not message.has("place") and not message.has("at"):
		return message
	var spot: Array = _run._spot(message.get("place", message.get("at")))
	var place := _table(_table(_run.s.get("places")).get(message.get("place")))
	return message.merged({"spot": [spot[0], 0.0, spot[1]], "radius": place.get("radius", 0.0)}, true)


func _ear() -> Dictionary:
	var view: Control = window.view
	var middle: Vector2 = view.to_map(view.size * 0.5)
	return {"at": Vector3(middle.x, 0.0, middle.y), "high": absf(view.to_map(view.size).y - view.to_map(Vector2.ZERO).y) * HIGH}


func _stream(file: Variant) -> RefCounted:
	return window.heard.of(window.files.media_reader).sound(window.files.pack_reader(), file) as RefCounted if file is String and window.files.has_sound(file) else null


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}
