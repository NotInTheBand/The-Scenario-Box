extends Node
## Plays what a scenario brings along to hear: the recording of a line, and music. Also the short tones of our own (chime.gd). Makes no decision and knows no scenario.
##
## It has channels of its own for sound, so that nothing of the game's gets louder, softer or different. They are there only
## while something plays, and `let_go` takes them away at once.

signal line_over                     # a recording has reached its end by itself

const CHANNELS := {"voices": "ScenarioBoxVoices", "radio": "ScenarioBoxRadio", "music": "ScenarioBoxMusic", "signals": "ScenarioBoxSignals"}
const UNDER_VOICES := 0.4            # how loud music stays while somebody speaks
const STANDS_STILL := 0.3            # seconds without a step of the battle until a recording waits, too
const SILENT := 0.0001

## From the player's settings. `voices`, `music` and `signals` from 0 to 100. Without `subtitles` a line's text goes while its recording plays.
var volumes := {"voices": 100.0, "music": 70.0, "signals": 25.0}
var subtitles := true

var _voice: AudioStreamPlayer
var _with_battle := false            # whether the recording waits when the battle does
var _since_step := 0.0
var _battle_time := -1.0
var _held := false
var _music: AudioStreamPlayer        # the one that plays or comes
var _file := ""
var _under := 1.0
var let_gone := 0                    # how often everything was stopped, so that music.gd doesn't take it for the end of a track
var _level := 1.0                    # what the story has made of the music's loudness
var _level_to := 1.0
var _level_speed := 0.0              # in a second
var _chime: AudioStreamPlayer
var _chimed := -10.0                 # when, in seconds of the computer's clock


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	let_go()


## Also in a running battle. What isn't in `values` stays.
func use(values: Dictionary) -> void:
	for what in volumes:
		var value: Variant = values.get(what)
		if value is float or value is int:
			volumes[what] = clampf(float(value), 0.0, 100.0)
	if values.get("subtitles") is bool:
		subtitles = values.subtitles
	_set_volumes()


# --- Recordings --------------------------------------------------------------------------------------

## `from`: where to begin, for somebody who comes in the middle of it. `with_battle`: it stops while the battle stands still.
## False if there is nothing to hear.
func say_line(stream: AudioStream, by := "near", from := 0.0, with_battle := true) -> bool:
	stop_line()
	if stream == null or from >= stream.get_length() - 0.05:
		return false
	_make_channels()
	_voice = _player(stream, CHANNELS.radio if by == "radio" else CHANNELS.voices)
	_with_battle = with_battle
	_since_step = 0.0
	_held = false
	_voice.finished.connect(_line_is_over)
	_voice.play(maxf(from, 0.0))
	return true


func stop_line() -> void:
	_remove(_voice)
	_voice = null


func is_talking() -> bool:
	return _voice != null


## What the battle's clock says now. Recordings of a battle play only as long as it goes on.
func step(battle_time: float) -> void:
	if battle_time != _battle_time:
		_since_step = 0.0
	_battle_time = battle_time


func _line_is_over() -> void:
	stop_line()
	line_over.emit()


# --- Music -------------------------------------------------------------------------------------------

## In place of what plays now, or silence with null. `loudness` from 1 to 100. `turns`: round and round, without a gap.
## `fade`: how long the change takes. `from`: seconds into it. Which file comes when is worked out in music.gd.
func play_music(stream: AudioStream, file := "", loudness := 100.0, turns := false, fade := 2.0, from := 0.0) -> void:
	if _music != null:
		_fade(_music, SILENT, fade, true)
		_music = null
	_file = ""
	if stream == null:
		return
	_file = file
	_make_channels()
	_music = _player(stream.duplicate(), CHANNELS.music)       # its own, so that nobody else's begins to turn
	music_turns(turns)
	var mine := _music
	_music.finished.connect(func() -> void:
		if _music == mine:
			_music = null
			_file = ""
		_remove(mine))
	_music.volume_linear = SILENT
	_music.play(from)
	_fade(_music, clampf(loudness, 1.0, 100.0) / 100.0, fade, false)


## Whether what plays begins again by itself. Also while it plays.
func music_turns(yes: bool) -> void:
	if _music == null:
		return
	var stream := _music.stream
	if stream is AudioStreamWAV:
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD if yes else AudioStreamWAV.LOOP_DISABLED
	elif "loop" in stream:
		stream.loop = yes


## Seconds into the track, or -1 when it is over.
func music_at() -> float:
	return _music.get_playback_position() if _music != null else -1.0


## How loud one track is, while it plays.
func music_loudness(loudness: float, fade: float) -> void:
	if _music != null:
		_fade(_music, clampf(loudness, 1.0, 100.0) / 100.0, fade, false)


func music_loudness_now() -> float:
	return _music.volume_linear * 100.0 if _music != null else 0.0


## How loud all of the scenario's music is for now, from 0 to 1. The player's own volume comes on top.
func music_level(level: float, fade := 0.0) -> void:
	_level_to = clampf(level, 0.0, 1.0)
	_level_speed = absf(_level_to - _level) / fade if fade > 0.0 else 0.0
	if _level_speed == 0.0:
		_level = _level_to
		_set_volumes()


## The file of the music that plays now, "" for none.
func music_now() -> String:
	return _file


func _fade(player: AudioStreamPlayer, to: float, seconds: float, then_gone: bool) -> void:
	if player.has_meta("fade"):
		player.get_meta("fade").kill()
	if seconds <= 0.0:
		player.volume_linear = to
		if then_gone:
			_remove(player)
		return
	# A tween of its own node goes with it.
	var tween := player.create_tween().set_ignore_time_scale(true)
	tween.tween_property(player, "volume_linear", to, seconds)
	if then_gone:
		tween.tween_callback(_remove.bind(player))
	player.set_meta("fade", tween)


# --- Our own tones -----------------------------------------------------------------------------------

## One at a time, and never two within a second: whoever gets three goals at once hears it once.
## `urgent`: a question waits for an answer, so it always comes.
func signal_with(stream: AudioStream, urgent := false) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if stream == null or volumes.signals <= 0.0 or not urgent and now - _chimed < 1.0:
		return
	_chimed = now
	_make_channels()
	_remove(_chime)
	_chime = _player(stream, CHANNELS.signals)
	var mine := _chime
	_chime.finished.connect(func() -> void:
		if _chime == mine:
			_chime = null
		_remove(mine))
	_chime.play()


# --- Both --------------------------------------------------------------------------------------------

func _process(seconds: float) -> void:
	if _level != _level_to:
		_level = move_toward(_level, _level_to, seconds * _level_speed)
		_set_volumes()
	if _voice == null and _music == null and _under == 1.0:
		return
	_since_step += seconds
	if _voice != null:
		var still := _with_battle and _since_step > STANDS_STILL
		if still != _held:
			_held = still
			_voice.stream_paused = still
	var wanted := UNDER_VOICES if _voice != null and not _held else 1.0
	if _under != wanted:
		_under = move_toward(_under, wanted, seconds * 2.0)
		_set_volumes()


## Stops everything and gives the game its list of channels back as it was. Waits for no later frame.
func let_go() -> void:
	let_gone += 1
	for child in get_children():
		_remove(child)
	_voice = null
	_music = null
	_chime = null
	_file = ""
	_under = 1.0
	_level = 1.0
	_level_to = 1.0
	for name_ in CHANNELS.values():
		var i := AudioServer.get_bus_index(name_)
		if i > 0:
			AudioServer.remove_bus(i)


func _player(stream: AudioStream, channel: String) -> AudioStreamPlayer:
	var made := AudioStreamPlayer.new()
	made.stream = stream
	made.bus = channel
	add_child(made)
	return made


func _remove(what: Node) -> void:
	if what != null and is_instance_valid(what) and not what.is_queued_for_deletion():
		what.stop()
		what.queue_free()


# They stand behind all of the game's own, so that none of those gets another number.
func _make_channels() -> void:
	if CHANNELS.values().all(func(name_: String) -> bool: return AudioServer.get_bus_index(name_) > 0):
		return
	for what in ["voices", "music", "signals", "radio"]:
		if AudioServer.get_bus_index(CHANNELS[what]) > 0:
			continue
		var i := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(i, CHANNELS[what])
		if what == "radio":
			AudioServer.set_bus_send(i, CHANNELS.voices)
			# What a radio leaves of a voice: neither the deep nor the high.
			for cut in [AudioEffectHighPassFilter.new(), AudioEffectLowPassFilter.new()]:
				cut.cutoff_hz = 380.0 if cut is AudioEffectHighPassFilter else 3400.0
				cut.db = AudioEffectFilter.FILTER_12DB
				AudioServer.add_bus_effect(i, cut)
	_set_volumes()


func _set_volumes() -> void:
	for what in volumes:
		var i := AudioServer.get_bus_index(CHANNELS[what])
		if i > 0:
			var now: float = volumes[what] / 100.0 * (_under * _level if what == "music" else 1.0)
			AudioServer.set_bus_mute(i, now <= 0.0)
			AudioServer.set_bus_volume_linear(i, maxf(now, SILENT))
