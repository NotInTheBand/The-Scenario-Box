extends RefCounted
## The joining player's side. Asks for nothing before the player said yes, and believes nothing of what comes.
## Files go into a folder of their own under `incoming`. Once all .json is there, has the right fingerprints and passed the
## checker, the folder moves to `received`. Voices and pictures may follow later. Nothing ever goes into a mods folder.

signal changed

const STALLED := 20.0                # seconds without a piece until the rest is asked for again
const MOST_TRIES := 4
const MOST_PIXELS := 2048           # as in the reader
const OFFER_EVERY := 3.0             # seconds. Looking at an offer can mean reading every file and checking the scenario
const TELL_EVERY := 32 * 1024
const MOST_EARLY := 512 * 1024        # bytes that may come while the files before them are checked. A host sends less than that without an answer
const MOST_IN_A_LOBBY := 100 * 1024 * 1024     # then the player is asked again

var letters
var parcels
var check: Callable                  # (folder, scenario, absent: Array) -> String: "" or what is wrong. `absent`: its voices and pictures, which may be missing or broken. May take many frames
var stop_check := func() -> void: pass          # nobody waits for its answer any more
var post: Callable                   # (to: int, bytes) -> bool
var host := 0                        # the lobby's owner, as Steam says
var store                            # store.gd: where it is kept
var home: String:
	get: return store.home

var state := ""                      # "", offered, getting, checking, ready, refused, no, lost
var why := ""
var parcel := {}
var folder := ""                     # where the scenario is, once ready
var media_missing := false

var _yes := {}                       # id of a pack -> said yes in this lobby: true with its voices and pictures, false without
var _wanted := []                    # indexes still to come, in order
var _file: FileAccess
var _hash: HashingContext
var _at := 0
var _ask_number := 0
var _got := 0                        # since the last request
var _told := 0
var _all := 0                        # in this lobby
var _quiet := 0.0
var _tries := 0
var _letters_waiting := []
var _offer := []                     # the newest one that waits for its turn, with `have`
var _offer_wait := 0.0
var _turn := 0                       # rises when what is being checked doesn't matter any more
var _early := []                     # pieces that came during a check
var _early_bytes := 0


## `have`: gives the packs the player installed or made, {fingerprint: folder}. Sees only what comes from the lobby's owner.
func hear(from: int, bytes: PackedByteArray, have := Callable()) -> void:
	if from == host and host != 0:
		take(from, letters.read(bytes), have)


## The same for a message that was read already.
func take(from: int, d: Dictionary, have := Callable()) -> void:
	if from != host or host == 0:
		return
	match d.get("m", ""):
		"offer":
			_offer = [d.get("parcel"), have]
			_next_offer()
		"piece":
			if state != "checking":
				_piece(d)
			elif _early_bytes + d.bytes.size() <= MOST_EARLY and _early.size() < 1000:
				_early.append(d)
				_early_bytes += d.bytes.size()


## Also after a "no", or when the host had fallen silent. `to` is the print of the offer that was on the screen: the host can
## change it in the moment in which the player presses, and then the new one is asked about.
func yes(with_media := true, to: Variant = null) -> void:
	if state in ["offered", "no", "lost"] and (to == null or to is String and to == parcel.get("print", "")):
		_yes[parcel.id] = with_media
		_all = 0
		_begin()


## The connection was closed for a match and is open again: goes on with what was still missing.
func again() -> void:
	if not _wanted.is_empty() and state in ["getting", "ready"]:
		_letters_waiting = []
		_ask()


## The voices and pictures after all, for a scenario that is here without them.
func get_media() -> void:
	if state == "ready" and media_missing and _wanted.is_empty():
		_yes[parcel.id] = true
		_ask()


## Takes back an earlier yes to this pack, too: whatever the host offers next is asked about again.
func no() -> void:
	if state in ["offered", "getting", "checking"]:
		_yes.erase(parcel.get("id", ""))
		_forget_check()
		_close()
		_be("no")
		_tell("no")


## The player left the lobby. Whole files stay in `incoming` for a day, so that a second try goes faster.
func leave() -> void:
	_forget_check()
	_close()
	host = 0
	_yes = {}
	_all = 0
	_letters_waiting = []
	_offer = []
	parcel = {}
	folder = ""
	_be("")


func share() -> float:
	var all := 0.0
	for f in parcel.get("files", []):
		all += f[1]
	var rest := 0.0
	for i in _wanted:
		rest += parcel.files[i][1]
	return clampf((all - rest + _at) / all, 0.0, 1.0) if all > 0.0 else 0.0


func tick(seconds: float) -> void:
	while not _letters_waiting.is_empty() and post.call(host, _letters_waiting[0]):
		_letters_waiting.pop_front()
	_offer_wait -= seconds
	_next_offer()
	if _wanted.is_empty() or not state in ["getting", "ready"]:
		return
	_quiet += seconds
	if _quiet > STALLED:
		_tries += 1
		if _tries > MOST_TRIES:
			_close()
			if state == "ready":            # only voices and pictures are missing: `get_media` can ask for them again
				changed.emit()
				return
			_be("lost", "the host's computer doesn't answer")
			return
		_ask()


# A host that sends offer after offer may not keep this computer busy: one every few seconds, and only the newest.
func _next_offer() -> void:
	if _offer.is_empty() or _offer_wait > 0.0:
		return
	var o := _offer
	_offer = []
	_offer_wait = OFFER_EVERY
	_offered(o[0], o[1].call() if o[1].is_valid() else {})


func _offered(p, have: Dictionary) -> void:
	if p is Dictionary and p.get("print") is String and p.get("print") == parcel.get("print", "-") and p.get("scenario") is String and p.scenario == parcel.scenario and state in ["offered", "getting", "checking", "ready"]:
		_tell("asked" if state == "offered" else state)
		return
	_forget_check()
	_close()
	parcel = {}
	folder = ""
	var wrong: String = parcels.why_not(p)
	if wrong != "":
		_be("refused", wrong)
		return
	parcel = {}                             # only what belongs in it: all of it is written to the disk later
	for key in ["parcel", "id", "scenario", "title", "version", "needs", "files", "print"]:
		parcel[key] = p[key]
	parcel.title = parcels.shown(parcel.title, 80)
	for f in parcel.files:
		f[1] = int(f[1])
	# A pack of the player's own with mistakes in it doesn't count, whatever the host says: nothing that comes later checks it again.
	_be("checking")
	var turn := _turn
	var own: String = have.get(parcel.print, "")
	var own_is_good: bool = own != "" and await check.call(own, parcel.scenario, _absent()) == ""
	if turn != _turn:
		return
	var kept: bool = not own_is_good and await _is_kept()
	if turn != _turn:
		return
	if own_is_good:
		folder = have[parcel.print]
		media_missing = false
		_be("ready")
		_tell("ready")
	elif kept:
		store.used(parcel)
		_ready_now()
	elif _yes.has(parcel.id) and _all < MOST_IN_A_LOBBY:     # the host changed a scenario the player already said yes to
		_begin()
	else:
		_be("offered")
		_tell("asked")


func _begin() -> void:
	DirAccess.make_dir_recursive_absolute(_incoming())
	_tries = 0
	_be("getting")
	_ask()


# Asks for every file that isn't there yet. Data first: a match needs it, and it is small. Then the smallest, so that no voice waits for a song.
func _ask() -> void:
	_drop_open_file()
	_wanted = []
	var media := []
	for i in parcel.files.size():
		var f: Array = parcel.files[i]
		if not _is_there(_base(), f):
			(_wanted if f[0].get_extension() == "json" else media).append(i)
	var only_media := _wanted.is_empty()
	media_missing = not media.is_empty()
	media.sort_custom(func(a: int, b: int) -> bool: return parcel.files[a][1] < parcel.files[b][1] or parcel.files[a][1] == parcel.files[b][1] and a < b)
	if _yes.get(parcel.id, false):
		_wanted.append_array(media)
	_quiet = 0.0
	if only_media and state == "getting":
		_data_is_there()
		return
	if _wanted.is_empty():
		return
	_ask_number = _ask_number % 255 + 1
	_got = 0
	_told = 0
	_send({"m": "want", "print": parcel.print, "ask": _ask_number, "files": _wanted})


func _piece(d: Dictionary) -> void:
	if _wanted.is_empty() or not state in ["getting", "ready"] or d.ask != _ask_number:
		return
	var i: int = _wanted[0]
	if d.file != i or d.at != _at:
		return
	var f: Array = parcel.files[i]
	if _at + d.bytes.size() > f[1]:
		_lose("a file is longer than it said")
		return
	if _file == null:
		var path := _base() + "/" + String(f[0])
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		_file = FileAccess.open(_part_of(f), FileAccess.WRITE)
		if _file == null:
			_lose("this computer couldn't save it")
			return
		_hash = HashingContext.new()
		_hash.start(HashingContext.HASH_SHA256)
	if not _file.store_buffer(d.bytes):
		_lose("this computer couldn't save it. Is the disk full?")
		return
	_hash.update(d.bytes)
	_at += d.bytes.size()
	_got += d.bytes.size()
	_all += d.bytes.size()
	_quiet = 0.0
	_tries = 0
	if _got - _told >= TELL_EVERY or _at == f[1]:
		_told = _got
		_send({"m": "got", "print": parcel.print, "ask": _ask_number, "bytes": _got})
	if _at == f[1]:
		_whole(f)
	changed.emit()


func _whole(f: Array) -> void:
	_file.close()
	_file = null
	_at = 0
	if _hash.finish().hex_encode() != f[2]:
		_lose("a file arrived damaged, or isn't what the host said")
		return
	if not _looks_right(_part_of(f), f[0].get_extension()):
		_lose("a file isn't what its name says")
		return
	if DirAccess.rename_absolute(_part_of(f), _base() + "/" + String(f[0])) != OK:
		_lose("this computer couldn't save it")
		return
	_wanted.pop_front()
	if state == "getting" and (_wanted.is_empty() or parcel.files[_wanted[0]][0].get_extension() != "json"):
		_data_is_there()
	if f[0].get_extension() != "json" and _wanted.is_empty():
		media_missing = false


# All .json has come: check it. Then the match can begin. Voices and pictures may still be on their way.
func _data_is_there() -> void:
	_write_mod_file()
	var turn := _turn
	var on_the_way := _got > 0
	_be("checking")
	var wrong: String = await check.call(_incoming(), parcel.scenario, _absent())
	if turn != _turn:
		return
	if wrong == "":
		store.throw_away(home, _kept())
		DirAccess.make_dir_recursive_absolute(_kept().get_base_dir())
		if DirAccess.rename_absolute(_incoming(), _kept()) != OK:
			wrong = "this computer couldn't save it"
	if wrong != "":
		_close()
		store.throw_away(home, _incoming())
		_be("refused", wrong)
		_tell("refused")
		return
	DirAccess.remove_absolute(_incoming().get_base_dir())
	store.came(parcel)
	if on_the_way:                          # the same request goes on, now with the media
		folder = _kept()
		_be("ready")
		_tell("ready")
		var early := _early
		_forget_early()
		for d in early:
			_piece(d)
	else:
		_ready_now()


func _ready_now() -> void:
	_forget_early()
	folder = _kept()
	_be("ready")
	_tell("ready")
	_ask()
	changed.emit()


func _forget_check() -> void:
	_turn += 1
	_forget_early()
	stop_check.call()


func _forget_early() -> void:
	_early = []
	_early_bytes = 0


func _lose(text: String) -> void:
	_close()
	if state == "ready":                    # only a voice or picture failed: play on without it
		media_missing = true
		changed.emit()
		return
	store.throw_away(home, _incoming())
	_be("refused", text)
	_tell("refused")


# Whether an earlier copy is still exactly this parcel. One that somebody changed is fetched anew.
func _is_kept() -> bool:
	if not DirAccess.dir_exists_absolute(_kept()):
		return false
	for f in parcel.files:
		if f[0].get_extension() == "json" and not _is_there(_kept(), f):
			return false
	return await check.call(_kept(), parcel.scenario, _absent()) == ""      # the Box may be newer than on the day it came


# Voices and pictures never stop a scenario that came from a host, whether they are missing or can't be read.
func _absent() -> Array:
	return store.media_of(parcel)


func _is_there(base: String, f: Array) -> bool:
	var path := base + "/" + String(f[0])
	return FileAccess.file_exists(path) and FileAccess.get_sha256(path) == f[2]


# The pack's own mod.json is never sent. This one has only what the Box itself needs.
func _write_mod_file() -> void:
	var f := FileAccess.open(_incoming() + "/mod.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"id": parcel.id, "name": parcel.id, "version": parcel.version, "depends": ["scenario_box"] + parcel.needs}, "\t"))
		f.close()


func _looks_right(path: String, kind: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var b := f.get_buffer(36)
	match kind:
		"png":
			if b.size() < 36 or b.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]) or b.slice(12, 16) != "IHDR".to_ascii_buffer():
				return false
			var wide := b[16] << 24 | b[17] << 16 | b[18] << 8 | b[19]
			var high := b[20] << 24 | b[21] << 16 | b[22] << 8 | b[23]
			return wide > 0 and high > 0 and wide <= MOST_PIXELS and high <= MOST_PIXELS
		"ogg":
			return b.size() == 36 and b.slice(0, 4) == "OggS".to_ascii_buffer() and b.slice(29, 35) == "vorbis".to_ascii_buffer()
		"mp3":
			return b.size() == 36 and (b.slice(0, 3) == "ID3".to_ascii_buffer() or b[0] == 0xff and b[1] & 0xe0 == 0xe0)
		"wav":
			return b.size() == 36 and b.slice(0, 4) == "RIFF".to_ascii_buffer() and b.slice(8, 12) == "WAVE".to_ascii_buffer()
		"qoa":
			return b.size() == 36 and b.slice(0, 4) == "qoaf".to_ascii_buffer()
	return true


# Half a file lies outside the pack's folder, so that the reader never meets one.
func _part_of(f: Array) -> String:
	return "%s/incoming/%s.part" % [home, String(f[2]).left(32)]


func _base() -> String:
	return _kept() if state == "ready" else _incoming()


func _incoming() -> String:
	return "%s/incoming/%s/%s" % [home, parcel.print.left(16), parcel.id]


func _kept() -> String:
	return "%s/received/%s/%s" % [home, parcel.print.left(16), parcel.id]


func _be(new_state: String, text := "") -> void:
	state = new_state
	why = text
	changed.emit()


func _tell(what: String) -> void:
	_send({"m": "state", "print": parcel.get("print", ""), "state": what})


func _send(d: Dictionary) -> void:
	if _letters_waiting.size() < 100:
		_letters_waiting.append(letters.text(d))


func _drop_open_file() -> void:
	if _file != null:
		var path := _file.get_path()
		_file.close()
		_file = null
		DirAccess.remove_absolute(path)
	_at = 0


func _close() -> void:
	_drop_open_file()
	_wanted = []
	_got = 0
	_told = 0
