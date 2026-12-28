extends Node
## What the world around sounds like, played by Defilade - Radio. It has the functions of screens/around.gd, so whoever uses that one
## can use this one, and it hears the same: Radio gets the number, time and seed of each sound and works out the rest alike.
##
## It notes what goes on, also without Radio. When Radio comes back it hears all of it again, like a player who comes later.

signal all_over                      # the last one has ended by itself

const EVERY := 1.0                   # as there: seconds of battle until it is told anew where a moving one is
const MOST_KNOWN := 120              # as there: that go on, also those too far away to be heard

var radio: RefCounted                # game/radio.gd
var sound_of := Callable()           # (what stands in `streams`) -> a sound of Radio's, or null
var ear := Callable():               # where one listens, if no camera of this window looks: () -> {at, high}, and `side` and `wide`
	set(to):
		ear = to
		_tell_ear()

var only_now := false                # for a maker who listens: without Radio it is over at once, and they are told

var _all := []                       # what goes on: {n, name, where, with_battle, options, streams, playing}
var _time := -1.0                    # of the battle
var _off := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Before anything else.
func setup(the_radio: RefCounted, the_sounds: Callable) -> void:
	radio = the_radio
	sound_of = the_sounds
	radio.came.connect(_again)
	radio.went.connect(_lost)


## As in screens/around.gd. What stands in `streams` is only handed to `sound_of`.
func play(message: Dictionary, entry: Dictionary, streams: Array, with_battle := true) -> void:
	var n := int(_number(message.get("n"), 0.0))
	var loud := clampf(_number(message.get("loudness"), _number(entry.get("loudness"), 100.0)), 0.0, 100.0) / 100.0
	var fade := clampf(_number(message.get("fade"), 0.0), 0.0, 600.0)
	var spot: Variant = null
	if message.has("place") or message.has("at"):
		spot = _spot(message.get("spot"))
		if spot == null:
			return                       # it moves, and is nowhere now
	for e in _all:
		if n > 0 and e.n == n and e.with_battle == with_battle and not e.ends:
			e.options.loudness = loud
			if spot != null:
				e.options["at"] = spot
			if e.playing != null:
				if spot != null:
					e.playing.move_to(spot)
				e.playing.set_loudness(loud, fade)
			return
	if only_now and _now() == null:
		all_over.emit.call_deferred()
		radio.miss()
		return
	if streams.is_empty() or _all.size() >= MOST_KNOWN and not _forget_an_old_one():
		return
	var again: Variant = entry.get("repeat", false)
	var pause := seconds(entry.get("pause"))
	var options := {"loudness": loud, "fade": fade, "radius": clampf(_number(message.get("radius"), 0.0), 0.0, 100000.0), "reach": clampf(_number(entry.get("reach"), 200.0), 1.0, 100000.0),
		"repeat": true if is_same(again, true) else clampf(_number(again, 1.0), 1.0, 1000.0), "one": is_same(entry.get("one"), true), "shuffle": is_same(entry.get("shuffle"), true),
		"pause": pause, "pause_up_to": maxf(seconds(entry.get("pause_up_to")), pause), "seed": int(_number(message.get("seed"), n)), "pauses": with_battle}
	if spot != null:
		options["at"] = spot
	var speed := clampf(_number(message.get("speed"), 1.0), 0.8, 1.25)
	if speed != 1.0:
		options["speed"] = speed         # only then, because Radio's API 1.0 doesn't know it
	if with_battle:
		options["starts"] = maxf(_number(message.get("starts"), maxf(_time, 0.0)), 0.0)
	var e := {"n": n, "name": str(message.get("sound", "")), "where": _where(message), "with_battle": with_battle, "options": options, "streams": streams, "ends": false, "playing": null}
	_all.append(e)
	_begin(e)


## One goes along with somebody, who is there now.
func move(message: Dictionary) -> void:
	var spot: Variant = _spot(message.get("spot"))
	for e in _all:
		if e.with_battle and e.n == int(_number(message.get("n"), 0.0)) and e.options.has("at") and spot != null:
			e.options.at = spot
			if e.playing != null:
				e.playing.move_to(spot)


## Ends those with this name, "" for all of them. `where`: only at this place.
func end(message: Dictionary) -> void:
	var fade := clampf(_number(message.get("fade"), 0.0), 0.0, 600.0)
	for e in _all.duplicate():
		if message.has("n") and int(_number(message.n, 0.0)) != e.n or not str(message.get("sound", "")) in ["", e.name]:
			continue
		if (message.has("place") or message.has("at")) and _where(message) != e.where:
			continue
		_end(e, fade)


## Everything that goes with the battle, or everything without one.
func end_all(with_battle: bool, fade: float) -> void:
	for e in _all.duplicate():
		if e.with_battle == with_battle:
			_end(e, fade)


## What the battle's clock says now.
func step(battle_time: float) -> void:
	_time = battle_time
	if _now() != null:
		_now().clock(battle_time)


## The names of those that go on now, whether they can be heard from here or not.
func names() -> Array:
	return _all.filter(func(e: Dictionary) -> bool: return not e.ends).map(func(e: Dictionary) -> String: return e.name)


## The names of those that really play.
func heard() -> Array:
	return _all.filter(func(e: Dictionary) -> bool: return e.playing != null and e.playing.is_heard()).map(func(e: Dictionary) -> String: return e.name)


## Stops everything at once.
func let_go() -> void:
	for e in _all.duplicate():
		_end(e, 0.0)
	_time = -1.0


## "1:30" as 90. Anything else is 0, because the file may come from a stranger.
static func seconds(time: Variant) -> float:
	return clampf(float(time.get_slice(":", 0).to_int() * 60 + time.get_slice(":", 1).to_int()), 0.0, 60000.0) if time is String and time.contains(":") else 0.0


# --- With Radio --------------------------------------------------------------------------------------

func _exit_tree() -> void:
	let_go()


func _now() -> RefCounted:
	return radio.now() if radio != null else null


func _begin(e: Dictionary) -> void:
	if _now() == null:
		return
	var sounds: Array = e.streams.map(sound_of).filter(func(s: Variant) -> bool: return s != null)
	var made: RefCounted = _now().play(sounds, e.options) if not sounds.is_empty() else null
	if made == null or not made.is_playing():
		_over(e)                         # it can't be played, or was over long ago
		return
	e.playing = made
	made.finished.connect(_over.bind(e))


# Ended by itself. Radio says the same of each when it goes, but those go on once it is back.
func _over(e: Dictionary) -> void:
	if e.playing != null and _now() == null:
		return
	if not _forget(e) or e.ends or not _all.is_empty():
		return
	all_over.emit.call_deferred()


func _end(e: Dictionary, fade: float) -> void:
	if e.playing == null:
		_forget(e)
	elif not e.ends:
		e.ends = true                    # `finished` takes it out of the list
		e.playing.stop(fade)
	elif fade <= 0.0:
		e.playing.stop()


func _forget(e: Dictionary) -> bool:
	for i in _all.size():
		if is_same(_all[i], e):
			_all.remove_at(i)
			return true
	return false


# Without Radio nobody says what is over, so the oldest that ends some time makes room.
func _forget_an_old_one() -> bool:
	if _now() == null:
		for e in _all:
			if not is_same(e.options.repeat, true):
				return _forget(e)
	return false


func _lost() -> void:
	for e in _all.duplicate():
		e.playing = null
		if e.ends:
			_forget(e)


func _again() -> void:
	_tell_ear()
	if _time >= 0.0:
		_now().clock(_time)
	for e in _all.duplicate():
		e.options.fade = 0.0
		_begin(e)


func _tell_ear() -> void:
	if _now() != null:
		_now().listen_from(ear)


# --- Small things ------------------------------------------------------------------------------------

static func _where(message: Dictionary) -> String:
	return str(message.place) if message.has("place") else (str(message.at) if message.has("at") else "")


static func _spot(value: Variant) -> Variant:
	if value is Array and value.size() == 3 and value.all(func(x: Variant) -> bool: return (x is float or x is int) and is_finite(x)):
		return Vector3(value[0], value[1], value[2])
	return null


static func _number(value: Variant, otherwise: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else otherwise
