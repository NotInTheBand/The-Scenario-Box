extends Node
## Plays what a scenario brings along to hear: the recording of a line, and music. Also the short tones of our own (chime.gd). Makes no decision and knows no scenario.
##
## It has channels of its own for sound, so that nothing of the game's gets louder, softer or different. They are there only
## while something plays, and `let_go` takes them away at once.

signal line_over                     # a recording has reached its end by itself

const CHANNELS := {"voices": "ScenarioBoxVoices", "radio": "ScenarioBoxRadio", "noises": "ScenarioBoxNoises", "music": "ScenarioBoxMusic", "around": "ScenarioBoxAround", "signals": "ScenarioBoxSignals"}
const SETS := {"music": "music", "voices": "voices", "noises": "noises", "around": "sounds", "signals": "signals"}     # channel -> the player's setting for it
const UNDER_VOICES := {"music": 0.4, "around": 0.5}     # how loud these stay while somebody speaks
const FOR_NOISES := 0.8              # noises need no more than this part of it: nobody has to make out words in them
const STAYS_DOWN := 1.2              # seconds until the others come back, or they would swell up between two lines
const APART := 0.25                  # seconds that noises may be away from their text, when the battle runs slower or faster than the clock
const STANDS_STILL := 0.3            # seconds without a step of the battle until a recording waits, too
const NEAR_ENOUGH := 1.0             # seconds that the place of a resting piece may be off
const SILENT := 0.0001
const LIMITERS := 3                  # at the end of each channel for sounds from files. One alone doesn't hold back everything
const MADE_HERE := ["noises", "signals"]     # never too loud. They go without limiters, which would change how a shout sounds
const USUAL := {"voices": 100.0, "noises": 60.0, "music": 70.0, "sounds": 80.0, "signals": 25.0}      # what a player hears who has set nothing

## From the player's settings. One number from 0 to 100 for each name in SETS. Without `subtitles` a line's text goes while its recording plays.
var volumes := USUAL.duplicate()
var subtitles := true

var _voice: AudioStreamPlayer
var _voice_end := INF                # in seconds of the recording
var _with_battle := false            # whether the recording waits when the battle does
var _since_step := 0.0
var _battle_time := -1.0
var _held := false
var _noise := false                  # the voice is noises
var _said_at := 0.0                  # when they began, by the battle's clock
var _early := false                  # they wait for their text
var _music: AudioStreamPlayer        # the one that plays or comes
var _rests: AudioStreamPlayer        # one that stands still, to go on after `_music`
var _rests_file := ""
var _file := ""
var _quiet := 0.0                    # 0 to 1: how far the others have gone down for somebody who speaks
var _since_said := INF               # seconds since somebody spoke
var let_gone := 0                    # how often everything was stopped, so that music.gd doesn't take it for the end of a track
var _part := Vector2(0.0, INF)       # what is heard of the file, in seconds: "clips" in pack.json can cut off its ends
var _turns := false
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


## Whether the player hears any of it, one of the names in `volumes`.
func is_on(what: String) -> bool:
	return volumes[what] > 0.0


# --- Recordings --------------------------------------------------------------------------------------

## `from`: where to begin, for somebody who comes in the middle of it. `with_battle`: it stops while the battle stands still.
## False if there is nothing to hear.
func say_line(stream: AudioStream, by := "near", from := 0.0, with_battle := true) -> bool:
	stop_line()
	if stream == null:
		return false
	# What "clips" in pack.json cut off (media.gd puts it on the sound) isn't heard and doesn't count.
	from = maxf(from, 0.0) + stream.get_meta("from", 0.0)
	_voice_end = minf(stream.get_meta("to", INF), stream.get_length())
	if from >= _voice_end - 0.05:
		return false
	_make_channels()
	_voice = _player(not_for_music(stream), CHANNELS.radio if by == "radio" else CHANNELS.voices)
	_with_battle = with_battle
	_since_step = 0.0
	_held = false
	_voice.finished.connect(_line_is_over)
	_voice.play(from)
	return true


## The noises of a line (noises.gd), in place of a recording. After a pause they go on where the text is.
func say_noises(stream: AudioStream, by := "near", with_battle := true, from := 0.0) -> bool:
	if volumes.noises <= 0.0 or not say_line(stream, "near", from, with_battle):
		return false
	_voice.bus = CHANNELS.noises
	_voice.volume_linear = {"shout": 1.4, "thought": 0.6}.get(by, 1.0)
	_noise = true
	_early = false
	_said_at = _battle_time - from
	return true


## Whether what is heard now is noises.
func is_noise() -> bool:
	return _voice != null and _noise


func stop_line() -> void:
	_remove(_voice)
	_voice = null
	_noise = false


func is_talking() -> bool:
	return _voice != null


## Where in the recording the one who speaks is, in seconds of the file.
func voice_at() -> float:
	return _voice.get_playback_position() if _voice != null else -1.0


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
## `fade`: how long the change takes. `from`: seconds into it. `later`: the file that goes on after this one. If it plays now, it only
## stands still meanwhile: to begin an .mp3 in its middle takes the engine a tenth of a second, and the battle would jerk.
## Which file comes when is worked out in music.gd.
func play_music(stream: AudioStream, file := "", loudness := 100.0, turns := false, fade := 2.0, from := 0.0, later := "") -> void:
	var rested := _rests if stream != null and file == _rests_file and file != "" else null
	if rested != null:
		if absf(rested.get_playback_position() - _part_of(stream).x - from) < NEAR_ENOUGH:
			_rests = null
		else:
			rested = null
	if _music != null:
		if later != "" and later == _file and _rests == null and rested == null:
			_rests = _music
			_rests_file = _file
			_fade(_music, SILENT, fade, _stand_still.bind(_music))
		else:
			_fade(_music, SILENT, fade, _remove.bind(_music))
		_music = null
	if _rests != null and later != _rests_file:
		_remove(_rests)
		_rests = null
	_file = ""
	if stream == null:
		return
	_file = file
	_make_channels()
	_part = _part_of(stream)
	if rested != null:
		_music = rested
		_music.stream_paused = false
		music_turns(turns)
		_fade(_music, clampf(loudness, 1.0, 100.0) / 100.0 * gain_of(stream), fade)
		return
	_music = _player(_for_music(stream), CHANNELS.music)
	music_turns(turns)
	var mine := _music
	_music.finished.connect(func() -> void:
		if _music == mine:
			_music = null
			_file = ""
		if _rests == mine:
			_rests = null
		_remove(mine))
	_music.volume_linear = SILENT
	_music.play(_part.x + from)
	_fade(_music, clampf(loudness, 1.0, 100.0) / 100.0 * gain_of(stream), fade)


# Music may begin to turn while it plays, and nobody else's sound may. So a sound that is also heard as something else, or that still
# fades out, gets a copy. All others play as they are: copying a song of five minutes holds up a picture for about 15 ms.
func _for_music(stream: AudioStream) -> AudioStream:
	if stream.has_meta("elsewhere") or get_children().any(func(n: Node) -> bool: return n is AudioStreamPlayer and n.stream == stream):
		return stream.duplicate()
	stream.set_meta("in_music", true)
	return stream


## For whoever plays a sound as anything but music, see `_for_music`.
static func not_for_music(stream: AudioStream) -> AudioStream:
	if stream.has_meta("in_music"):
		stream = stream.duplicate()
		stream.remove_meta("in_music")
	stream.set_meta("elsewhere", true)
	return stream


## Whether what plays begins again by itself. Also while it plays.
func music_turns(yes: bool) -> void:
	_turns = yes
	if _music == null:
		return
	var stream := _music.stream
	if _is_cut():
		yes = false                      # begins anew in `_process`, or the silence would be heard
	if stream is AudioStreamWAV:
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD if yes else AudioStreamWAV.LOOP_DISABLED
	elif "loop" in stream:
		stream.loop = yes


## Seconds into the track, or -1 when it is over.
func music_at() -> float:
	return maxf(_music.get_playback_position() - _part.x, 0.0) if _music != null else -1.0


## How long a sound is without what "clips" cut off, in seconds.
static func length_of(stream: AudioStream) -> float:
	var part := _part_of(stream)
	return maxf(part.y - part.x, 0.0)


static func _part_of(stream: AudioStream) -> Vector2:
	return Vector2(stream.get_meta("from", 0.0), minf(stream.get_meta("to", INF), stream.get_length()))


func _is_cut() -> bool:
	return _music != null and (_part.x > 0.0 or _part.y < _music.stream.get_length())


## How loud one track is, while it plays.
func music_loudness(loudness: float, fade: float) -> void:
	if _music != null:
		_fade(_music, clampf(loudness, 1.0, 100.0) / 100.0 * gain_of(_music.stream), fade)


func music_loudness_now() -> float:
	return _music.volume_linear * 100.0 / gain_of(_music.stream) if _music != null else 0.0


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


# Only if it is still the one that rests: it may be wanted again while it still gets softer.
func _stand_still(player: AudioStreamPlayer) -> void:
	if player == _rests:
		player.stream_paused = true


func _fade(player: AudioStreamPlayer, to: float, seconds: float, then := Callable()) -> void:
	if player.has_meta("fade"):
		player.get_meta("fade").kill()
	if seconds <= 0.0:
		player.volume_linear = to
		if then.is_valid():
			then.call()
		return
	# A tween of its own node goes with it.
	var tween := player.create_tween().set_ignore_time_scale(true)
	tween.tween_property(player, "volume_linear", to, seconds)
	if then.is_valid():
		tween.tween_callback(then)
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
	if _voice == null and _music == null and _quiet == 0.0:
		return
	_since_step += seconds
	if _voice != null:
		var still := _with_battle and _since_step > STANDS_STILL
		if still != _held:
			_held = still
			_voice.stream_paused = still
			if _noise and not still:
				_early = false
				_noises_to_text()
		elif _noise and _with_battle and not still:
			_keep_to_text()
		if not still and _voice_end < _voice.stream.get_length() and _voice.get_playback_position() >= _voice_end:
			_line_is_over()
	# A little before the end, because a picture can come too late for it.
	if _is_cut() and _music.get_playback_position() >= _part.y - (0.03 if _turns else 0.0):
		if _turns:
			_music.seek(_part.x)
		else:
			_remove(_music)
			_music = null
			_file = ""
	_since_said = 0.0 if _voice != null and not _held else _since_said + seconds
	var wanted := _quiet if _since_said < STAYS_DOWN else 0.0
	if _since_said == 0.0:
		wanted = FOR_NOISES if _noise else 1.0
	if _quiet != wanted:
		_quiet = move_toward(_quiet, wanted, seconds * (3.3 if wanted > _quiet else 1.2))
		_set_volumes()


# A big battle can run slower than the clock, and then its text does, too. So noises wait a moment now and then, or jump ahead.
func _keep_to_text() -> void:
	var ahead := _voice.get_playback_position() - (_battle_time - _said_at)
	if ahead < -APART:
		_noises_to_text()
	elif _early != (ahead > (0.0 if _early else APART)):
		_early = not _early
		_voice.stream_paused = _early


func _noises_to_text() -> void:
	_voice.seek(clampf(_battle_time - _said_at, 0.0, _voice.stream.get_length() - 0.01))


## Stops everything and gives the game its list of channels back as it was. Waits for no later frame.
func let_go() -> void:
	let_gone += 1
	for child in get_children():
		_remove(child)
	_voice = null
	_music = null
	_rests = null
	_chime = null
	_file = ""
	_quiet = 0.0
	_since_said = INF
	_level = 1.0
	_level_to = 1.0
	for name_ in CHANNELS.values():
		var i := AudioServer.get_bus_index(name_)
		if i > 0:
			AudioServer.remove_bus(i)


## A copy of this sound that begins again by itself.
static func looped(stream: AudioStream) -> AudioStream:
	var own := stream.duplicate()
	if own is AudioStreamWAV:
		if own.format == AudioStreamWAV.FORMAT_QOA:
			own.loop_end = own.data[4] << 24 | own.data[5] << 16 | own.data[6] << 8 | own.data[7]
		else:
			own.loop_end = own.data.size() / (2 if own.format == AudioStreamWAV.FORMAT_16_BITS else 1) / (2 if own.stereo else 1)
		own.loop_mode = AudioStreamWAV.LOOP_FORWARD
	elif own is AudioStreamOggVorbis or own is AudioStreamMP3:
		own.loop = true
	return own


## By how much "clips" in pack.json make this sound louder or softer, as a factor.
static func gain_of(stream: AudioStream) -> float:
	return db_to_linear(clampf(stream.get_meta("gain", 0.0), -24.0, 12.0))


func _player(stream: AudioStream, channel: String) -> AudioStreamPlayer:
	var made := AudioStreamPlayer.new()
	made.stream = stream
	made.volume_linear = gain_of(stream)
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
	for what in ["voices", "noises", "music", "around", "signals", "radio"]:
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
			AudioServer.set_bus_volume_db(i, 3.0)       # about what a voice loses by that
		for k in 0 if what in MADE_HERE else LIMITERS:  # last of all, so that the player's volume always counts
			AudioServer.add_bus_effect(i, AudioEffectHardLimiter.new())
	_set_volumes()


func _set_volumes() -> void:
	for what in SETS:
		var i := AudioServer.get_bus_index(CHANNELS[what])
		if i > 0:
			var now: float = volumes[SETS[what]] / 100.0 * lerpf(1.0, UNDER_VOICES.get(what, 1.0), _quiet) * (_level if what == "music" else 1.0)
			AudioServer.set_bus_mute(i, now <= 0.0)
			AudioServer.set_bus_volume_linear(i, maxf(now, SILENT))
