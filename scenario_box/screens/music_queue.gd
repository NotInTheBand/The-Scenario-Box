extends RefCounted
## Which track of a scenario's music plays when: the order of several files, what waits for the end of a track, and what goes on after
## something short. It knows no sound and no window, only names of files and how long they are. music.gd moves it along and plays what `now` says.
##
## The same steps with the same `seed` give the same tracks on every computer, so whoever joins late hears what the others hear.

const MOST_WAITING := 20
const MOST_TURNS := 5000             # tracks gone through at once, for somebody who comes in late
const SHORTEST := 0.05               # seconds. Whatever is shorter is no track
const FADE := 2.0

## Name -> entry of the scenario's part `music`. Nothing in it is trusted.
var all := {}
## (file) -> seconds, 0 if there is no such sound on this computer.
var length := Callable()

## What plays: {name, seed, fade, pause, loudness, once, files, order, round, i, file, at, long, rests} or {} for silence.
## `at`: seconds into the track. `rests`: seconds of silence still to come before the next one.
var now := {}
## How the last change goes over, in seconds.
var fade := FADE
var _waits := []                     # [{name, seed, fade, back}]: what begins at the end of a track, one after the other
var _back := {}                      # what goes on after `now`, as it was
var _went_back := false              # the last change led there
var _known := {}                     # file -> seconds


## `music`: a name, "" for silence. `after`: once the track that plays is over. `back`: once, and then what played before goes on.
## `turn`: the track with which a queue begins that isn't mixed, from 0. True if something else plays now.
func play(music: String, seed_ := 0, how_long := FADE, after := false, back := false, turn := 0) -> bool:
	var asked := {"name": music, "seed": seed_, "fade": maxf(how_long, 0.0), "back": back, "turn": turn}
	if after and not now.is_empty() and now.rests <= 0.0:
		if _waits.size() < MOST_WAITING:
			_waits.append(asked)
		return false
	_waits.clear()
	var before := now
	var changed := _begin(asked)
	if changed and back and is_same(_back, before) and not before.is_empty() and before.rests <= 0.0:
		# While it gets softer it is still heard, so it goes on from where it was heard last.
		before.at = fposmod(before.at + fade, before.long) if before.order.size() == 1 and not before.once and before.fade <= 0.0 and before.pause <= 0.0 else minf(before.at + fade, before.long)
	# Two entries may name the same file. Then it isn't torn off to begin anew.
	if changed and not now.is_empty() and not before.is_empty() and before.rests <= 0.0 and now.file == before.file and now.at == 0.0:
		now.at = before.at
	return changed


## The next track, or what waits for the end of this one.
func next(how_long := FADE) -> bool:
	if now.is_empty():
		return false
	if now.rests > 0.0:                      # the next one is already on its way
		now.rests = 0.0
		fade = maxf(how_long, 0.0)
	else:
		_go_on(maxf(how_long, 0.0))
	return true


## To the last seconds of a track, from 0 in the order they play now, for whoever wants to hear how it goes on.
func to_the_change(track: int, seconds: float) -> void:
	if now.is_empty():
		return
	now.rests = 0.0
	now.i = clampi(track, 0, now.order.size() - 1)
	_take(now)
	now.at = maxf(left_now() - seconds, 0.0)


## The maker changed the entry that plays. The track goes on where it is, in the order of now. Is it no longer among them, the one in its
## place begins. True if something else plays now.
func changed(entry: Dictionary) -> bool:
	if now.is_empty():
		return false
	all[now.name] = entry
	var made := _made(now.name, now.seed, 0)
	if made.is_empty():
		now = {}
		return true
	if ["files", "shuffle", "fade", "pause", "once"].all(func(key: String) -> bool: return made[key] == now[key]):
		return false
	var before := now
	now = made
	var same := range(made.order.size()).filter(func(i: int) -> bool: return made.files[made.order[i]] == before.file)
	if same.is_empty():
		now.i = mini(before.i, made.order.size() - 1)
		_take(now)
		return true
	same.sort_custom(func(a: int, b: int) -> bool: return absi(a - before.i) < absi(b - before.i))
	now.i = same[0]
	_take(now)
	now.at = before.at
	now.rests = before.rests if made.pause > 0.0 else 0.0
	return before.rests > 0.0 and now.rests <= 0.0


## Time goes by. True if something else plays now.
func pass_by(seconds: float) -> bool:
	var changed := false
	for i in MOST_TURNS:
		if now.is_empty():
			return changed
		if turns_round():
			now.at = fposmod(now.at + seconds, now.long)
			return changed
		var left := left_now()
		if seconds < left:
			if now.rests > 0.0:
				now.rests -= seconds
			else:
				now.at += seconds
			return changed
		seconds -= maxf(left, 0.0)
		if now.rests > 0.0:
			now.rests = 0.0
			fade = 0.0
		else:
			now.at = now.long
			_over()
		changed = true
	return changed


## Seconds until something changes by itself.
func left_now() -> float:
	return INF if now.is_empty() else (now.rests if now.rests > 0.0 else now.long - _goes_over() - now.at)


## Whether one and the same file plays round and round, so that its player can do that by itself, without a gap.
func turns_round() -> bool:
	return not now.is_empty() and now.rests <= 0.0 and _waits.is_empty() and _back.is_empty() and not now.once and now.order.size() == 1 and now.fade <= 0.0 and now.pause <= 0.0


## Whether nothing is heard: nothing plays, or it is silent between two tracks.
func is_silent() -> bool:
	return now.is_empty() or now.rests > 0.0


## The file that goes on after something short, "" if none does.
func goes_on_later() -> String:
	return _back.get("file", "")


func waiting() -> Array:
	return _waits.map(func(w: Dictionary) -> String: return w.name)


## The files of an entry: `files`, or the one `file`. Each only if it is a text.
static func files_of(entry: Variant) -> Array:
	if not entry is Dictionary:
		return []
	var some: Variant = entry.get("files")
	return (some if some is Array else [entry.get("file")]).filter(func(f: Variant) -> bool: return f is String and f != "").slice(0, 20)


# --- Inside --------------------------------------------------------------------------------------

func _begin(asked: Dictionary) -> bool:
	fade = asked.fade
	if asked.name == "":
		_back = {}
		var was := not now.is_empty()
		now = {}
		return was
	if asked.name == now.get("name", "") and not asked.back and _back.is_empty():
		return false                         # it plays already, and just goes on
	if asked.name == _back.get("name", "") and not asked.back:
		now = _back
		_back = {}
		return true
	var made := _made(asked.name, asked.seed, asked.turn)
	if made.is_empty():
		# Nothing of it can be heard here. Then what is there after it: silence, or what played before.
		if asked.back:
			return false
		_back = {}
		now = {}
		return true
	if asked.back:
		if _back.is_empty():
			_back = now
		made.once = true
	else:
		_back = {}
	now = made
	return true


func _made(name: String, seed_: int, turn: int) -> Dictionary:
	var e: Variant = all.get(name)
	var files := files_of(e)
	if not files.any(_is_there):
		return {}
	var out := {"name": name, "seed": seed_, "fade": _time(e.get("fade")), "pause": _time(e.get("pause")), "loudness": _number(e.get("loudness"), 100.0), "shuffle": _yes(e.get("shuffle")),
		"once": _yes(e.get("once")), "files": files, "round": 0, "order": [], "i": 0, "at": 0.0, "rests": 0.0, "last": -1}
	out.order = _order(out)
	if turn > 0 and not out.shuffle:
		# By its place among all files, so that it is the same track for everybody, also where one is missing.
		out.i = maxi(out.order.find_custom(func(i: int) -> bool: return i >= turn % files.size()), 0)
	_take(out)
	return out


func _take(one: Dictionary) -> void:
	one["file"] = one.files[one.order[one.i]]
	one["long"] = _long(one.file)
	one.at = 0.0


# Each round is mixed anew, and never begins with the track that has just ended. What isn't there on this computer is left
# out only afterwards, so that the rest keeps the order the others hear.
func _order(one: Dictionary) -> Array:
	var out := range(one.files.size())
	if one.shuffle and out.size() > 1:
		_mix(out, one)
	one.last = out[-1]
	return out.filter(func(i: int) -> bool: return _is_there(one.files[i]))


static func _mix(out: Array, one: Dictionary) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = one.seed * 1009 + one.round
	for i in range(out.size() - 1, 0, -1):
		var other := dice.randi_range(0, i)
		var kept: int = out[i]
		out[i] = out[other]
		out[other] = kept
	if out[0] == one.last:
		out[0] = out[-1]
		out[-1] = one.last


# How long before its end a track gives way to the next.
func _goes_over() -> float:
	var how: float = minf(_waits[0].fade, now.long / 2.0) if not _waits.is_empty() else 0.0
	if _waits.is_empty() and not (now.once and now.i == now.order.size() - 1):
		how = 0.0 if now.pause > 0.0 else minf(now.fade, minf(now.long, _next_long()) / 2.0)
	elif _waits.is_empty() and not _back.is_empty():
		how = minf(FADE, now.long / 4.0)
	return how


func _next_long() -> float:
	return _long(now.files[now.order[now.i + 1]]) if now.i + 1 < now.order.size() else now.order.map(func(i: int) -> float: return _long(now.files[i])).min()


# The track has come to its end by itself.
func _over() -> void:
	var how := _goes_over()
	var silence: float = now.pause if _waits.is_empty() else 0.0
	_went_back = false
	_go_on(how)
	if silence > 0.0 and not now.is_empty() and not _went_back:
		now.rests = silence


func _go_on(how_long: float) -> void:
	fade = how_long
	if not _waits.is_empty():
		var asked: Dictionary = _waits.pop_front()
		asked.fade = how_long
		# What waits may be the same music again. Then it simply goes on with its next track.
		if asked.name != now.name or asked.back or not _back.is_empty():
			if asked.back:
				_next_track()                # so that it goes on with a new track afterwards, not with the last moment of this one
			_begin(asked)
			return
	_next_track()


func _next_track() -> void:
	now.rests = 0.0
	if now.i + 1 < now.order.size():
		now.i += 1
	elif now.once:
		now = _back
		_back = {}
		_went_back = true
		return
	else:
		now.round += 1
		now.i = 0
		now.order = _order(now)
	_take(now)


func _is_there(file: String) -> bool:
	return _long(file) >= SHORTEST


# Asked for each file once, because this is worked out in every frame.
func _long(file: String) -> float:
	if not _known.has(file):
		var out: Variant = length.call(file) if length.is_valid() else 0.0
		_known[file] = float(out) if (out is float or out is int) and is_finite(out) else 0.0
	return _known[file]


static func _yes(value: Variant) -> bool:
	return value is bool and value


static func _number(value: Variant, usual: float) -> float:
	return clampf(float(value), 1.0, 100.0) if value is float or value is int else usual


static func _time(value: Variant) -> float:
	if not value is String or value.get_slice_count(":") != 2:
		return 0.0
	return clampf(value.get_slice(":", 0).to_float() * 60.0 + value.get_slice(":", 1).to_float(), 0.0, 3600.0)
