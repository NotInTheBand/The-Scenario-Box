extends RefCounted
## What another mod gets when it asks for the sounds of the running mission through DefiladeSE's events:
##   var ask := {"api": api}
##   api.emit("scenario_box_sounds", ask)
##   var sounds = ask.get("sounds")          # null without the Box
## Everything in here is for this player's screen alone and changes nothing in the battle. docs/sounds-for-mods.md explains it.

const FIRST := 1000000000            # the numbers of ours begin here, far above those of the story engine
const MOST_A_SECOND := 60

var _screens: WeakRef                # screens.gd
var _n := FIRST
var _second := 0
var _asked := 0


func setup(screens: Node) -> void:
	_screens = weakref(screens)


## Plays an entry of the mission's `sounds` once, here. `options`: "loudness" from 0 to 100, "mark": false for no mark, "seen": true if
## the player sees it anyway. False if there is no such sound, no battle, or it was one too many.
func play(name: String, at: Vector3, options := {}) -> bool:
	var screens: Variant = _screens.get_ref()
	var entry := about(name)
	if screens == null or entry.is_empty() or not at.is_finite() or not _may():
		return false
	entry.erase("repeat")
	_n += 1
	var loud: Variant = options.get("loudness", entry.get("loudness", 100.0))
	return screens.play_for_mod({"m": "sound", "sound": name, "n": _n, "seed": randi(), "loudness": clampf(float(loud), 0.0, 100.0) if loud is float or loud is int else 100.0, "fade": 0.0,
		"at": [at.x, at.z], "spot": [at.x, at.y, at.z], "radius": 0.0}, entry, options.get("mark", true) == true and options.get("seen", false) != true)


## Only a mark around the player's character, without a sound. `strength` from 0 to 1. False if this player has no marks.
func mark(kind: String, at: Vector3, strength := 1.0) -> bool:
	var screens: Variant = _screens.get_ref()
	if screens == null or not at.is_finite() or not is_finite(strength) or not kinds().has(kind) or not is_from_person() or not _may():
		return false
	screens.hearing.mark(kinds()[kind].mark, at, strength, 100000.0)
	return true


## The entry of a sound with all that its kind fills in, or {}.
func about(name: String) -> Dictionary:
	var screens: Variant = _screens.get_ref()
	var entry: Variant = screens.sound_entry(name) if screens != null else null
	return entry.duplicate(true) if entry is Dictionary else {}


## The kinds, as in docs/words.md. {} without a battle.
func kinds() -> Dictionary:
	var screens: Variant = _screens.get_ref()
	return screens.hearing.kinds.duplicate(true) if screens != null else {}


## Where this player hears from: () -> Vector3, or null for nowhere. Until the battle ends or an empty Callable comes.
func hear_from(where := Callable()) -> void:
	var screens: Variant = _screens.get_ref()
	if screens != null:
		screens.hearing.instead = where
		screens.use_ears()


## Whether this player hears from the character and sees the marks. They can switch it off at any time.
func is_from_person() -> bool:
	var screens: Variant = _screens.get_ref()
	return screens != null and screens.hearing.is_wanted()


# A mod with a mistake in a loop mustn't take the whole computer's time.
func _may() -> bool:
	var now := Time.get_ticks_msec() / 1000
	if now != _second:
		_second = now
		_asked = 0
	_asked += 1
	return _asked <= MOST_A_SECOND
