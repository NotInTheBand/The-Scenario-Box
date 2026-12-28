extends RefCounted
## The one place in the Box that hands out whatever makes a sound: for the battle, the page and the editor alike. Nobody else loads
## sound.gd, music.gd, around.gd, noises.gd or chime.gd to play something.
##
## There are two ways, chosen by `by_radio`: the Box's own players, or the thin ones in by_radio/ at the top of the mod, which hand everything to the mod
## Defilade - Radio. Both have the same functions, so that nobody who plays something has to know which it is. What `of` gives for a
## file is a sound to hand on, and nothing else: with Radio it isn't one of the engine's.

## Off until the real game has shown that everything sounds the same. Together with it, `"requires": ["defilade_radio"]` goes into mod.json.
const PLAYS_BY_RADIO := false

var by_radio := PLAYS_BY_RADIO       # set it before somebody asks for a player
## game/radio.gd: `now()` gives Radio's object or null, the signals `came` and `went` say when that changes. Only for `by_radio`.
var radio: RefCounted
## Gets a path such as "screens/sound.gd" and returns the script.
var load_part := Callable()

var _packs := {}                     # media.gd by its number -> by_radio/media.gd


## Lines, noises and our own tones. One for each window that plays something.
func sound() -> Node:
	return _made("sound")


## The music of one mission. `with`: the `sound` it belongs to, so that `let_go` there ends it, too.
func music(with: Node) -> Node:
	var made := _made("music")
	if by_radio:
		made.new_steer = func() -> RefCounted: return load_part.call("screens/steer.gd").new()
	else:
		made.queue = load_part.call("screens/music_queue.gd").new()
	made.sound = with
	return made


## `with`: the `sound` whose channel and loudness it shares. Without one it is heard as it is, for the editor.
func around(with: Node = null) -> Node:
	var made := _made("around")
	if by_radio:
		made.setup(radio, func(what: Variant) -> RefCounted: return what.of(radio.now()) if what != null and radio.now() != null else null)
	elif with != null:
		made.bus = with.CHANNELS.around
		made.before = with._make_channels
	return made


## Whoever talks in noises. `voices_of`, `voice_of` and `times` stay with noises.gd: they only work something out.
func noises() -> RefCounted:
	return _made("noises")


func chime() -> RefCounted:
	return _made("chime")


## What gives the sounds of a pack to be played, with `sound`, `seconds` and `prepare` as in media.gd. For anything but playing, such as
## a picture or how loud a file is, take `media` itself.
func of(media: RefCounted) -> RefCounted:
	if not by_radio:
		return media
	var key := media.get_instance_id()
	if not _packs.has(key):
		_packs.clear()
		_packs[key] = load_part.call("by_radio/media.gd").new()
		_packs[key].radio = radio
	return _packs[key]


## These will be wanted in a moment. Our own players read a file as it begins, Radio reads it beside the game before that.
func soon(media: RefCounted, reader: RefCounted, files: Array) -> void:
	if by_radio:
		of(media).prepare(reader, files)


## A sound that isn't in a pack yet, or null if it can't be played.
func from_bytes(bytes: PackedByteArray, media: GDScript) -> RefCounted:
	if bytes.is_empty():
		return null
	return load_part.call("by_radio/media.gd").from_bytes(bytes, media) if by_radio else media.sound_from(bytes)


## Why nothing can be heard: "", or a word of game/radio.gd.
func trouble() -> String:
	return radio.trouble() if by_radio and radio != null else ""


## Somebody wants to hear something, in the editor. Without the radio they are told why it stays silent.
func wanted() -> void:
	if by_radio and radio != null and radio.now() == null:
		radio.miss()


## After a battle: the sounds of its pack don't have to wait for anybody.
func forget() -> void:
	_packs.clear()


func _made(what: String) -> Object:
	var made: Object = load_part.call(("by_radio/%s.gd" if by_radio else "screens/%s.gd") % what).new()
	if by_radio:
		made.radio = radio
	return made
