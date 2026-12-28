extends Node
## What the world around sounds like: rain, a siren in a town, guns far away. Many can play at the same time.
## It gets a message with a number, a time and a `seed`, and works out the rest alone: which file plays when, how loud it is from
## where the player looks, and what isn't worth playing. So it is the same on every screen, also for whoever comes later.
##
## Nothing in the story asks what is heard here. A sound that can't be played is left out without a word.

signal all_over                      # the last one has ended by itself

const MOST := 16                     # play at once. The quietest wait
const MOST_KNOWN := 120              # that go on, also those too far away to be heard
const STANDS_STILL := 0.3            # seconds without a step of the battle until these wait, too
const TOO_QUIET := 0.004             # of full loudness
const TAIL := 0.25                   # seconds in which one goes that the next one takes over from
const SHORTEST := 0.1                # seconds from one file to the next, however short it is
const STEPS := 1500                  # files that may be gone through in a frame, by all together, for whoever comes hours later
const HIGH_UP := 0.4                 # how much of the camera's height counts as distance
const SLOWEST := 0.8                 # `speed` in a message, so that ten steps out of three files don't sound alike. It is higher or lower with it, too
const FASTEST := 1.25
const EVERY := 1.0                   # seconds of battle until it is told anew where a moving one is
const TOO_FAR := 150.0               # metres in that time: it was set down somewhere else and doesn't glide there
const TO_ONE_SIDE := 60.0            # metres from its edge at which a place is heard fully from one side
const ONE_SIDE := 0.8                # what that means for whoever listens somewhere with `side`: 5 times as loud there as on the other

var bus := "Master"
var ear := Callable()                # where one listens, if not at the camera: () -> {at, high}. Then no side is heard, except with `side`: true,
									 # as it is on the screen, and `wide`, the metres at which it is heard fully from there
var before := Callable()             # called before something plays, to have the channel ready

var _all := []
var _time := -1.0                    # of the battle
var _own_time := 0.0                 # for a briefing and an ending, where no battle runs
var _since_step := 0.0
var _still := false
var _steps := STEPS
var _turned: Variant = null          # with `side`: {right, ahead} on the ground as the screen has them, and `by`, whose ears Godot takes


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## `message` as the story engine writes it (docs/messages.md), `entry` from the scenario's part `sounds`, `streams` its files.
## `with_battle`: false for a briefing or an ending, where `starts` counts from now.
func play(message: Dictionary, entry: Dictionary, streams: Array, with_battle := true) -> void:
	var n := int(_number(message.get("n"), 0))
	var loud := clampf(_number(message.get("loudness"), _number(entry.get("loudness"), 100.0)), 0.0, 100.0) / 100.0
	var fade := clampf(_number(message.get("fade"), 0.0), 0.0, 600.0)
	var spot: Variant = null
	if message.has("place") or message.has("at"):
		spot = _spot(message.get("spot"))
		if spot == null:
			return                       # it moves, and is nowhere now
	for e in _all:
		if n > 0 and e.n == n and e.with_battle == with_battle and not e.ends:
			e.wanted = loud
			e.speed = absf(loud - e.loud) / fade if fade > 0.0 else INF
			e.spot = spot
			e.there = spot
			return
	streams = streams.filter(func(s: Variant) -> bool: return s is AudioStream and long(s) > 0.0).map(_not_for_music)
	if streams.is_empty() or _all.size() >= MOST_KNOWN:
		return
	var now := _now(with_battle)
	var starts := _number(message.get("starts"), now) if with_battle else now + maxf(_number(message.get("starts"), 0.0), 0.0)
	var again: Variant = entry.get("repeat", false)
	var one: bool = is_same(entry.get("one"), true)
	var pause := seconds(entry.get("pause"))
	var e := {
		"n": n, "name": str(message.get("sound", "")), "where": _where(message), "with_battle": with_battle, "streams": streams, "one": one, "shuffle": is_same(entry.get("shuffle"), true),
		"rounds": (1 << 40) if is_same(again, true) else int(clampf(_number(again, 1.0), 1.0, 1000.0)), "pause": pause, "pause_up_to": maxf(seconds(entry.get("pause_up_to")), pause),
		"dice": RandomNumberGenerator.new(), "order": [], "last": -1, "stream": null, "begins": starts, "until": starts, "endless": false,
		"spot": spot, "there": spot, "speed_there": 0.0, "radius": clampf(_number(message.get("radius"), 0.0), 0.0, 100000.0) if spot != null else 0.0, "reach": clampf(_number(entry.get("reach"), 200.0), 1.0, 100000.0),
		"loud": 0.0 if fade > 0.0 and now < starts + fade else loud, "wanted": loud, "speed": loud / fade if fade > 0.0 else INF, "ends": false, "pace": clampf(_number(message.get("speed"), 1.0), SLOWEST, FASTEST), "player": null, "beside": false}
	e.dice.seed = int(_number(message.get("seed"), n))
	if streams.size() == 1 and e.pause_up_to <= 0.0 and is_same(again, true) and long(streams[0]) >= streams[0].get_length():
		e.stream = looped(streams[0])            # by itself, so that nobody hears where it begins anew
		e.endless = true
		e.until = INF
	_all.append(e)


## One goes along with somebody, who is there now. It glides, so that nobody hears it jump.
func move(message: Dictionary) -> void:
	var spot: Variant = _spot(message.get("spot"))
	for e in _all:
		if e.with_battle and e.n == int(_number(message.get("n"), 0)) and e.spot != null and spot != null:
			e.speed_there = e.spot.distance_to(spot) / EVERY if e.spot.distance_to(spot) < TOO_FAR else INF
			e.there = spot


## Ends those with this name, "" for all of them. `where`: only at this place.
func end(message: Dictionary) -> void:
	var fade := clampf(_number(message.get("fade"), 0.0), 0.0, 600.0)
	for e in _all.duplicate():
		if message.has("n") and int(_number(message.n, 0)) != e.n or not str(message.get("sound", "")) in ["", e.name]:
			continue
		if (message.has("place") or message.has("at")) and _where(message) != e.where:
			continue
		_end(e, fade)


## Everything that goes with the battle, or everything without one.
func end_all(with_battle: bool, fade: float) -> void:
	for e in _all.duplicate():
		if e.with_battle == with_battle:
			_end(e, fade)


func _end(e: Dictionary, fade: float) -> void:
	if fade <= 0.0 or e.player == null:
		_silence(e)
		_all.erase(e)
	elif not e.ends:
		e.ends = true
		e.wanted = 0.0
		e.speed = maxf(e.loud, 0.01) / fade


## What the battle's clock says now.
func step(battle_time: float) -> void:
	if battle_time != _time:
		_since_step = 0.0
	_time = battle_time


## The names of those that go on now, whether they can be heard from here or not.
func names() -> Array:
	return _all.filter(func(e: Dictionary) -> bool: return not e.ends).map(func(e: Dictionary) -> String: return e.name)


## The names of those that really play.
func heard() -> Array:
	return _all.filter(func(e: Dictionary) -> bool: return e.player != null).map(func(e: Dictionary) -> String: return e.name)


## Stops everything at once.
func let_go() -> void:
	for child in get_children():
		child.stop()
		child.queue_free()
	_all.clear()
	_time = -1.0
	_own_time = 0.0
	_since_step = 0.0
	_still = false


# --- In every frame ----------------------------------------------------------------------------------

func _process(passed: float) -> void:
	if _all.is_empty():
		return
	_since_step += passed
	_own_time += passed
	_still = _since_step > STANDS_STILL
	var from: Variant = _place(ear.call()) if ear.is_valid() else _ear()
	_turned = _turn() if from != null and from.get("side", false) else null
	var wanted := []
	_steps = STEPS
	for e: Dictionary in _all.duplicate():
		var holds: bool = e.with_battle and _still and not e.ends
		if e.player != null and e.player.stream_paused != holds:
			e.player.stream_paused = holds
		if holds:
			if e.player != null:
				wanted.append(e)
			continue
		var now := _now(e.with_battle)
		if now >= e.until and not _go_on(e, now):
			_silence(e, TAIL)
			_all.erase(e)
			if _all.is_empty():
				all_over.emit.call_deferred()
			continue
		if now >= e.begins:
			e.loud = move_toward(e.loud, e.wanted, minf(e.speed * passed, 1.0)) if is_finite(e.speed) else e.wanted
		if e.ends and e.loud <= 0.0:
			_silence(e)
			_all.erase(e)
			continue
		if e.spot != null and e.spot != e.there:
			e.spot = e.spot.move_toward(e.there, e.speed_there * passed) if is_finite(e.speed_there) else e.there
			if e.player is Node3D and not e.beside:
				e.player.position = e.spot
		e["now"] = e.loud * nearness(e, from) if e.stream != null and now >= e.begins else 0.0
		if e.now > TOO_QUIET:
			wanted.append(e)
		elif e.player != null:
			_silence(e)
	if wanted.size() > MOST:
		wanted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.now > b.now)
		for e: Dictionary in wanted.slice(MOST):
			_silence(e)
		wanted.resize(MOST)
	for e: Dictionary in wanted:
		if e.player == null and not (e.with_battle and _still) and not e.ends:
			_begin(e, _now(e.with_battle))
		elif e.player != null and e.spot != null and (e.beside != (_turned != null) or (e.player is Node3D) != (_turned != null or not ear.is_valid())) and not e.player.stream_paused:
			_other_ears(e)
		if e.player != null:
			e.player.volume_linear = maxf(e.now * gain_of(e.stream), 0.0001)
			if e.beside and _turned != null:
				_put_beside(e, from)
			elif e.player is Node3D and not e.beside:
				e.player.panning_strength = clampf(e.away / TO_ONE_SIDE, 0.0, 1.0)


# Listens somewhere else from now on, so that it needs another player, or only another place.
func _other_ears(e: Dictionary) -> void:
	if e.player is Node3D and (_turned != null or not ear.is_valid()):
		e.beside = _turned != null
		e.player.position = e.spot
		return
	_silence(e, TAIL)
	_begin(e, _now(e.with_battle))


# Godot hears it from the camera, so it is put beside the camera, in the direction in which it lies from the one who listens.
# Only the direction counts there. Worked out on the ground, or somebody who looks down steeply hears everything at the very side.
func _put_beside(e: Dictionary, from: Dictionary) -> void:
	var way := Vector3(e.spot.x - from.at.x, 0.0, e.spot.z - from.at.z)
	var there := Vector3(way.dot(_turned.right), 0.0, -way.dot(_turned.ahead))
	there = there.normalized() if there.length() > 0.01 else Vector3.FORWARD
	e.player.position = _turned.by.origin + _turned.by.basis.orthonormalized() * there * 10.0
	e.player.panning_strength = clampf(e.away / from.wide, 0.0, 1.0) * ONE_SIDE / clampf(ProjectSettings.get_setting("audio/general/3d_panning_strength", 0.5), 0.1, 1.0)


# From one file to the next, until the one is found that plays now. False when it was the last.
func _go_on(e: Dictionary, now: float) -> bool:
	while now >= e.until:
		if _steps <= 0:
			return true                          # goes on with it in the next frame
		_steps -= 1
		if e.order.is_empty():
			if e.rounds <= 0:
				return false
			e.rounds -= 1
			e.order = _order_of(e)
		_silence(e, TAIL)
		if e.last >= 0:                          # not before the first
			e.until += e.dice.randf_range(e.pause, e.pause_up_to)
		e.last = e.order.pop_front()
		e.stream = e.streams[e.last]
		e.begins = e.until
		e.until += maxf(long(e.stream) / e.pace, SHORTEST)
	return true


static func _order_of(e: Dictionary) -> Array:
	var count: int = e.streams.size()
	if e.one:
		var next: int = e.dice.randi() % count
		return [next if next != e.last or count == 1 else (next + 1) % count]
	var all := range(count)
	if e.shuffle and count > 1:
		for i in range(count - 1, 0, -1):
			var k: int = e.dice.randi() % (i + 1)
			var x: int = all[i]
			all[i] = all[k]
			all[k] = x
		if all[0] == e.last:                     # never the same twice in a row
			all.append(all.pop_front())
	return all


func _begin(e: Dictionary, now: float) -> void:
	var from: float = maxf(now - e.begins, 0.0)
	var length: float = long(e.stream) / e.pace
	if e.endless:
		from = fmod(from, length)
	elif from > length - 0.05:
		return
	if before.is_valid():
		before.call()
	var made: Node
	e.beside = e.spot != null and _turned != null
	if e.spot == null or ear.is_valid() and not e.beside:
		made = AudioStreamPlayer.new()
	else:
		made = AudioStreamPlayer3D.new()         # only for the side it comes from. How loud it is, is worked out here
		made.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		made.max_distance = 0.0
		made.attenuation_filter_cutoff_hz = 20500.0
		made.area_mask = 0
		made.position = e.spot
	made.stream = e.stream
	made.bus = bus
	made.volume_linear = maxf(e.now * gain_of(e.stream), 0.0001)
	add_child(made)
	made.pitch_scale = e.pace
	made.play((from * e.pace if from > 0.15 else 0.0) + e.stream.get_meta("from", 0.0))      # what begins now is heard from its very start
	e.player = made


func _silence(e: Dictionary, fade := 0.0) -> void:
	var player: Node = e.player
	e.player = null
	if player == null:
		return
	if fade <= 0.0:
		player.stop()
		player.queue_free()
		return
	var tween := player.create_tween().set_ignore_time_scale(true)
	tween.tween_property(player, "volume_linear", 0.0001, fade)
	tween.tween_callback(player.queue_free)


## How much of it is left where the player looks: all of it inside of its place, nothing beyond its reach. From high above, less.
static func nearness(e: Dictionary, ear: Variant) -> float:
	e["away"] = 0.0
	if e.spot == null:
		return 1.0
	if not ear is Dictionary:
		return 0.0
	e.away = maxf(Vector2(e.spot.x - ear.at.x, e.spot.z - ear.at.z).length() - e.radius, 0.0)
	var far: float = Vector2(e.away, ear.high * HIGH_UP).length() / e.reach
	return (1.0 - far) * (1.0 - far) if far < 1.0 else 0.0


# Where the player listens, and how high above it the camera is. null without a battlefield.
func _ear() -> Variant:
	var view := get_viewport()
	if view == null:
		return null
	var camera := view.get_camera_3d()
	var listener: Node3D = view.get_audio_listener_3d()
	if listener != null:
		return {"at": listener.global_position, "high": maxf(camera.global_position.y - listener.global_position.y, 0.0) if camera != null else 0.0}
	return {"at": camera.global_position, "high": 0.0} if camera != null else null


# What `ear` says, or null if it is no place.
static func _place(said: Variant) -> Variant:
	if not said is Dictionary or not said.get("at") is Vector3 or not said.at.is_finite():
		return null
	return {"at": said.at, "high": _number(said.get("high"), 0.0), "side": is_same(said.get("side"), true), "wide": clampf(_number(said.get("wide"), TO_ONE_SIDE), 1.0, 10000.0)}


# Which way right and ahead are on the ground for whoever looks at the screen. null without a camera: then no side can be heard.
func _turn() -> Variant:
	var view := get_viewport()
	var camera := view.get_camera_3d() if view != null else null
	if camera == null:
		return null
	var right := camera.global_basis.x * Vector3(1, 0, 1)
	if right.length() < 0.01:
		return null                          # it lies on its side
	right = right.normalized()
	var ears: Node3D = view.get_audio_listener_3d()
	return {"right": right, "ahead": Vector3.UP.cross(right), "by": (ears if ears != null else camera).global_transform}


# --- Small things ------------------------------------------------------------------------------------

func _now(with_battle: bool) -> float:
	return maxf(_time, 0.0) if with_battle else _own_time


static func _where(message: Dictionary) -> String:
	return str(message.place) if message.has("place") else (str(message.at) if message.has("at") else "")


static func _not_for_music(stream: AudioStream) -> AudioStream:
	if stream.has_meta("in_music"):              # it may turn round for ever there. As in sound.gd
		stream = stream.duplicate()
		stream.remove_meta("in_music")
	stream.set_meta("elsewhere", true)
	return stream


## How long it plays, without what "clips" in pack.json cut off (media.gd puts that on the sound).
static func long(stream: AudioStream) -> float:
	return minf(stream.get_meta("to", INF), stream.get_length()) - stream.get_meta("from", 0.0)


## By how much "clips" in pack.json make it louder or softer, as a factor.
static func gain_of(stream: AudioStream) -> float:
	return db_to_linear(clampf(stream.get_meta("gain", 0.0), -24.0, 12.0))


## The same sound, but it begins anew by itself.
static func looped(stream: AudioStream) -> AudioStream:
	if stream.has_meta("looped"):
		return stream.get_meta("looped")         # one copy for all who play it, because a recording can be large
	var own: AudioStream = stream.duplicate()
	if own is AudioStreamWAV:
		own.loop_mode = AudioStreamWAV.LOOP_FORWARD
		own.loop_begin = 0
		own.loop_end = int(stream.get_length() * stream.mix_rate)
	elif "loop" in own:
		own.loop = true
	stream.set_meta("looped", own)
	return own


## "1:30" as 90. Anything else is 0, because the file may come from a stranger.
static func seconds(time: Variant) -> float:
	return clampf(float(time.get_slice(":", 0).to_int() * 60 + time.get_slice(":", 1).to_int()), 0.0, 60000.0) if time is String and time.contains(":") else 0.0


static func _spot(value: Variant) -> Variant:
	if value is Array and value.size() == 3 and value.all(func(x: Variant) -> bool: return (x is float or x is int) and is_finite(x)):
		return Vector3(value[0], value[1], value[2])
	return null


static func _number(value: Variant, otherwise: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else otherwise
