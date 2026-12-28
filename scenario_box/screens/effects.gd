extends RefCounted
## Sounds with a `kind`: steps, a shot, breaking glass. They come often and close together, so this stands before around.gd and sees to
## it that they don't sound like a machine or like a wall of noise: another file each time, a little louder or softer, never too many of
## one kind, never the same twice in one moment. A sound without a kind, or one that goes on until it is stopped, only passes through.
##
## What a kind means is in words.json under `sound_kinds`. What the entry left out is filled in before (`whole_sound` in format/reader.gd).

const SAME_SPOT := 3.0               # metres. Within these, the same sound in the same moment is one
const MOST_NAMES := 200              # whose last file is remembered
const LET_GO := 0.06                 # seconds in which one ends that makes room

var around: Node                     # screens/around.gd, or its twin
var kinds := {}                      # name -> its entry in words.json
## Where one listens: () -> {"at": Vector3, "high": metres}, or null without a battlefield.
var ear := Callable()
var hearing: CanvasLayer             # hearing.gd, gets a mark for each that plays. null in the editor

var _now := 0.0                      # of the battle
var _going := []                     # [{"n", "name", "kind", "from", "until", "loud", "spot", "reach", "radius"}]
var _last := {}                      # name of a sound -> the file that was heard last


## As in around.gd. `lengths`: how many seconds each of `sounds` is heard. False if it was one too many.
func play(message: Dictionary, entry: Dictionary, sounds: Array, lengths: Array, with_battle := true, with_mark := true) -> bool:
	var kind: Variant = kinds.get(entry.get("kind")) if entry.get("kind") is String else null
	if not kind is Dictionary or entry.get("repeat", false) is not bool or entry.get("repeat", false) or not with_battle:
		around.play(message, entry, sounds, with_battle)
		if with_battle and with_mark:
			_mark(message, entry, 0.0, true)
		return true
	var there := range(sounds.size()).filter(func(i: int) -> bool: return sounds[i] != null)
	if there.is_empty():
		return true
	var dice := RandomNumberGenerator.new()
	dice.seed = int(_number(message.get("seed"), _number(message.get("n"), 0.0)))
	var loud := clampf(_number(message.get("loudness"), _number(entry.get("loudness"), 100.0)), 0.0, 100.0) / 100.0
	var vary := clampf(_number(entry.get("vary"), 0.0), 0.0, 30.0) / 100.0
	loud *= 1.0 - vary * dice.randf()
	var name := str(message.get("sound", ""))
	message = message.merged({"loudness": loud * 100.0}, true)
	if not entry.get("one", false):          # all of its files, in their order or mixed, as the maker wants it
		around.play(message, entry, sounds, with_battle)
		if with_mark:
			_mark(message, entry, _number(lengths.reduce(func(a: Variant, b: Variant) -> float: return float(a) + float(b), 0.0), 0.0))
		return true
	var which: int = there[dice.randi() % there.size()]
	if which == _last.get(name) and there.size() > 1:
		which = there[(there.find(which) + 1) % there.size()]
	var speed := clampf(1.0 + vary * dice.randf_range(-1.0, 1.0), 0.8, 1.25)        # higher and shorter, or lower and longer. around.gd takes no more
	message["speed"] = speed
	var length := _number(lengths[which], 0.0) / speed
	var from := _number(message.get("starts"), _now)
	var one := {"n": int(_number(message.get("n"), 0.0)), "name": name, "kind": entry.kind, "from": from, "until": from + length, "loud": loud,
		"spot": _spot(message.get("spot")), "reach": clampf(_number(entry.get("reach"), 200.0), 1.0, 100000.0), "radius": maxf(_number(message.get("radius"), 0.0), 0.0)}
	if one.until <= _now:
		return true                          # over before this player came
	if not _has_room(one, kind):
		return false
	if _last.size() >= MOST_NAMES:
		_last.clear()
	_last[name] = which
	_going.append(one)
	around.play(message, entry, [sounds[which]], with_battle)
	if with_mark:
		_mark(message, entry, length)
	return true


func _mark(message: Dictionary, entry: Dictionary, length: float, goes_on := false) -> void:
	if hearing != null:
		hearing.add(message, entry, length, goes_on)


## What the battle's clock says now.
func step(battle_time: float) -> void:
	if battle_time < _now:
		_going.clear()                       # another battle, or an earlier moment of this one
	_now = battle_time


func let_go() -> void:
	_going.clear()
	_last.clear()
	_now = 0.0


# With too many of its kind the softest has to go, here where this player listens. That may be the new one.
func _has_room(one: Dictionary, kind: Dictionary) -> bool:
	_going = _going.filter(func(e: Dictionary) -> bool: return e.until > _now)
	var gap := _number(kind.get("gap"), 0.0)
	var from: Variant = ear.call() if ear.is_valid() else null
	var others := []
	for e: Dictionary in _going:
		if e.name == one.name and absf(e.from - one.from) < gap and _is_near(e.spot, one.spot):
			return false
		if e.kind == one.kind and e.from < one.until and one.from < e.until:
			others.append(e)
	if others.size() < int(_number(kind.get("at_once"), 4.0)):
		return true
	var softest: Dictionary = others[0]
	for e: Dictionary in others:
		if strength(e, from) < strength(softest, from):
			softest = e
	if strength(softest, from) >= strength(one, from) or softest.n <= 0:
		return false
	_going.erase(softest)
	around.end({"n": softest.n, "sound": softest.name, "fade": LET_GO})
	return true


## How much of a sound arrives where one listens, from 0 to 1, as around.gd works it out.
static func strength(e: Dictionary, from: Variant) -> float:
	if e.spot == null or not from is Dictionary:
		return e.loud
	var away := maxf(Vector2(e.spot.x - from.at.x, e.spot.z - from.at.z).length() - e.radius, 0.0)
	var far: float = Vector2(away, _number(from.get("high"), 0.0) * 0.4).length() / e.reach
	return e.loud * (1.0 - far) * (1.0 - far) if far < 1.0 else 0.0


static func _is_near(a: Variant, b: Variant) -> bool:
	return a == b if a == null or b == null else a.distance_to(b) < SAME_SPOT


static func _spot(value: Variant) -> Variant:
	if value is Array and value.size() == 3 and value.all(func(x: Variant) -> bool: return (x is float or x is int) and is_finite(x)):
		return Vector3(value[0], value[1], value[2])
	return null


static func _number(value: Variant, otherwise: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else otherwise
