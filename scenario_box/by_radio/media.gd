extends RefCounted
## Sounds of a pack for Radio. It never gets a path, only the bytes, and looks through them itself with the same media.gd as we have.
## It reads them beside the game when they are wanted, so nothing here waits for a file.

const MOST_KEPT := 400               # sounds that are remembered. They are only names here, the sound itself lies with Radio


## One sound, as every player in by_radio/ wants it.
class OurSound:
	var read := Callable()           # gives the bytes. Runs beside the game
	var how := {}                    # for Radio's `load_bytes`
	var length := Callable()         # seconds that are heard
	var _of := 0                     # the Radio that has it
	var _there: RefCounted

	## The same for Radio, which may be another one than last time. `at_once`: read it in this picture, for a line that is said now.
	func of(radio: RefCounted, at_once := false) -> RefCounted:
		if _there == null or _of != radio.get_instance_id():
			_of = radio.get_instance_id()
			_there = radio.load_bytes(read, how.merged({"now": at_once}))
		return _there

	func seconds() -> float:
		return length.call()


var radio: RefCounted                # game/radio.gd
var _sounds := {}


## A sound of the open pack, or null if there is none. One that Radio finds damaged ends as soon as it begins.
func sound(reader: RefCounted, file: Variant) -> RefCounted:
	if reader == null or not file is String or not reader.has_sound(file):
		return null
	# The maker may put another file in its place, or cut it anew.
	var clip: Dictionary = reader.clip(file)
	var key := [reader.folder, file, FileAccess.get_modified_time(reader.folder.path_join(file)), clip.duplicate()]
	if not _sounds.has(key):
		if _sounds.size() >= MOST_KEPT:
			_sounds.clear()
		var made := OurSound.new()
		made.read = reader.bytes.bind(file)
		made.length = reader.sound_seconds.bind(file)
		made.how = {"title": file.get_file().get_basename().replace("_", " ")}
		for part in ["gain", "from", "to"]:
			if clip.has(part):
				made.how[part] = float(clip[part])
		_sounds[key] = made
	return _sounds[key]


func seconds(reader: RefCounted, file: Variant) -> float:
	return reader.sound_seconds(file) if reader != null and file is String else 0.0


## Radio reads all of these now, beside the game, so that they begin without a wait.
func prepare(reader: RefCounted, files: Array) -> void:
	var there: RefCounted = radio.now() if radio != null else null
	for file in files if there != null else []:
		var one := sound(reader, file)
		if one != null:
			one.of(there)


static func from_bytes(bytes: PackedByteArray, media: GDScript) -> RefCounted:
	var x: Dictionary = media.look_through(bytes)
	if x.why != "":
		return null
	var made := OurSound.new()
	made.read = func() -> PackedByteArray: return bytes
	made.length = func() -> float: return x.get("seconds", 0.0)
	return made
