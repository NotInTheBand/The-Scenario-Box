extends RefCounted
## What a mission and the player's radio (the mod Defilade - Radio) have to do with each other: it asks whether the mission's music
## may play in place of the player's, hands on what the story asks for, and puts the mission's station on the dial. Everything goes
## through Radio's public interface, the same that every mod has. It never tells the story anything, because everybody in a match
## answers for themselves. docs/messages.md, "The player's radio", says what comes in here.
##
## Nobody has to wait for the answer: until a yes and after a no Radio lets the mission's music run on without being heard.

signal changed                       # what `answer`, `asks` or `is_heard` says

const DIAL := [30.0, 87.5]
const USUAL := 54.5                  # where a mission's station stands if the maker said nothing
const LETTERS := 80
const MOST_ASKED := 200              # requests that are kept for a radio that comes later
const SILENCE := ["none"]            # a name that no music of a mission can have. For Radio it is a list without a song

## What Radio gave us, or null. Set it with `use`.
var radio: Object
## The mission's hold on the radio (`take_over`), or null. Whoever plays the mission's music through Radio asks this one.
var take: Object
var station: Object

var _play := {}                      # as for `begin_scenario` in screens.gd
var _title := ""
var _key := ""
var _wishes := {}
var _briefs := false                 # the question stands on our page, not on the radio
var _is_ours := false                # Radio left the question to us, so the player may choose on our page
var is_from_before := false            # nobody pressed anything this time: the answer of last time counts
var _said := {}                      # what the player answered since the game started, so that "start over" doesn't ask again
var _sounds := {}                    # file -> Radio's sound, one for music and station together
var _asked := []                     # [{message, when}]: since the last music that began at once
var _widget := ""
var _lends := ""                     # the player's own radio plays "now", or "after" the track that plays. "" if not


## Radio is there, there again, or gone (null). In the middle of a mission it is told everything anew.
func use(the_radio: Object) -> void:
	if the_radio == radio:
		return
	radio = the_radio
	_let_go()
	if not _play.is_empty():
		_ask()
	changed.emit()


## A mission begins. `title` ready to read. `play` needs data, pack, scenario, testing, and for the sound:
## `sound_bytes`: (file) -> a function that gives its bytes, also beside the game, and `sound_clip`: (file) -> {gain, from, to}.
## `briefs`: a briefing comes first, and the question stands on it.
func begin(play: Dictionary, title: String, briefs := false) -> void:
	over()
	_play = play
	_title = title.left(LETTERS) if title != "" else "The Scenario Box"
	_key = "%s/%s" % [play.get("pack", ""), play.get("scenario", "")]
	_wishes = wishes_of(play.get("data"))
	_briefs = briefs
	_ask()
	changed.emit()


## The mission is over, however it ended. The player's radio goes on where it was.
func over() -> void:
	_let_go()
	_play = {}
	_wishes = {}
	_asked.clear()
	_widget = ""
	changed.emit()


## What a scenario wishes: {music, hide, starts_hidden}. Nothing in it is trusted.
static func wishes_of(data: Variant) -> Dictionary:
	var s: Dictionary = data if data is Dictionary else {}
	var e: Dictionary = s.radio if s.get("radio") is Dictionary else {}
	var some: bool = s.get("music") is Dictionary and not s.music.is_empty()
	var hidden := is_same(e.get("hide_widget"), true)
	return {"music": some and not is_same(e.get("take_over"), false), "hide": hidden or _hides([s.get("events"), s.get("own_steps")]), "starts_hidden": hidden}


## "waiting", "asking", "yes", "no", or "" if there is nothing to answer.
func answer() -> String:
	return take.answer() if take != null else ""


func asks() -> bool:
	return answer() == "asking"


## Whether the question belongs on the briefing. Not if Radio knows the answer: from the player's setting, or because they gave it there.
func may_choose() -> bool:
	return take != null and _briefs and _is_ours


## What the question is about, for its words: {music, hide}.
func wishes() -> Dictionary:
	return {"music": _wishes.get("music", false), "hide": _wishes.get("hide", false)}


## Whether the mission's music is heard through Radio at the moment.
func is_heard() -> bool:
	return take != null and take.is_heard()


## The player answered on our page, for this mission. "For every mission" stands only in Radio's own settings.
## Radio takes one answer for each question. So whoever thinks again while the page is open is asked anew, and answers that.
func decide(yes: bool) -> void:
	is_from_before = false
	if (may_choose() or asks()) and not _is_test():
		_said[_key] = yes                # at once: another mod may get its turn before ours is asked anew
	if may_choose() and answer() == ("no" if yes else "yes"):
		_end_take()
		_take_over()
	if take != null:
		take.reply(yes)


## The page is closed. No answer is a no, and the radio can still be given at any time. If the page had no question on it
## (`stood_there`), because Radio wasn't there yet when it opened, Radio asks.
func close_question(stood_there := true) -> void:
	_briefs = false
	if answer() == "waiting":            # another mod had its turn all along, so nobody could answer here. Radio asks when it is ours
		stood_there = false
	elif not asks():
		return
	if stood_there:
		decide(false)
	else:
		_end_take()
		_take_over()


## What belongs to no message: the briefing and the closing screen. "" for silence.
func play(music: String, fade := 2.0) -> void:
	hear({"m": "music", "music": music, "fade": fade, "seed": randi() % 1000000})


## The closing screen has no music, so the player's own plays there again. Their answer stays, for "start over".
func give_back() -> void:
	hear({"m": "music", "music": "radio"})
	hear({"m": "radio_widget", "is": "shown"})


## `music`, `next_track`, `music_loudness` and `radio_widget`, see docs/messages.md. True if it was one of them.
func hear(message: Dictionary) -> bool:
	match message.get("m"):
		"music", "next_track", "music_loudness":
			_keep(message)
			_do(message, _number(message.get("gone"), -1.0))
		"radio_widget":
			_widget = message.is if message.get("is") is String else ""
			_show_widget()
		_:
			return false
	return true


# --- Inside -------------------------------------------------------------------------------------------

func _ask() -> void:
	is_from_before = false
	if radio == null or not radio.is_open():
		return
	_take_over()
	if asks() and (_is_test() or _said.has(_key)):
		decide(_is_test() or _said[_key])                # the maker pressed "Play it", or it was answered before
		is_from_before = true
	var s := station_of(_play.get("data"), _title, _play.get("words", Callable()))
	if not s.is_empty():
		s.songs = s.songs.map(_sound)
		s["mission"] = _title
		station = radio.add_station(s)


func _take_over() -> void:
	if _wishes.music or _wishes.hide:
		take = radio.take_over({"title": _title, "music": _wishes.music, "hide_widget": _wishes.hide, "own_question": _briefs or _is_test() or _said.has(_key), "lists": _lists()})
	if take != null:
		take.changed.connect(_heard_answer)
		_is_ours = asks()
		_show_widget()
		for one in _asked:
			_do(one.message, one.gone + (Time.get_ticks_msec() - one.when) / 1000.0)


func _let_go() -> void:
	_end_take()
	if station != null:
		station.remove()
	station = null
	_sounds.clear()


func _end_take() -> void:
	if take != null:
		if take.changed.is_connected(_heard_answer):
			take.changed.disconnect(_heard_answer)
		take.end()
	take = null
	_is_ours = false
	_lends = ""


# Also when they take the radio back later, or give it again.
func _heard_answer() -> void:
	if asks():                           # another mod had its turn until now
		_is_ours = true
		if _is_test() or _said.has(_key):
			var before: bool = _is_test() or _said[_key]
			decide(before)
			is_from_before = true
			changed.emit()               # `decide` has told it already, but not that this is last time's answer
			return
	if answer() in ["yes", "no"] and not _is_test():
		_said[_key] = answer() == "yes"
	changed.emit()


# From the editor. Whoever built the music wants to hear it.
func _is_test() -> bool:
	return is_same(_play.get("testing"), true)


func _show_widget() -> void:
	if take != null:
		take.widget(_widget if _widget in ["shown", "hidden", "locked"] else "hidden" if _wishes.starts_hidden else "shown")


# Everything since the last music that began at once, and the last loudness. The rest makes no difference any more. A piece that may
# play already, or shares a file with one that does, goes on where it is. So then what came before still counts, as in engine.gd.
func _keep(message: Dictionary) -> void:
	var begins := func(m: Dictionary) -> bool: return m.get("m") == "music" and not is_same(m.get("after"), true) and not is_same(m.get("back"), true)
	var is_loudness := func(one: Dictionary) -> bool: return one.message.m == "music_loudness"
	if message.m == "music_loudness":
		_asked = _asked.filter(func(one: Dictionary) -> bool: return not is_loudness.call(one))
	elif begins.call(message):
		var pieces := _asked.filter(func(one: Dictionary) -> bool: return not is_loudness.call(one))
		if not pieces.is_empty() and begins.call(pieces[-1].message) and is_same(pieces[-1].message.get("music"), message.get("music")):
			return                       # the same once more just goes on
		if not pieces.any(func(one: Dictionary) -> bool: return one.message.m == "music" and _is_alike(one.message.get("music"), message.get("music"))):
			_asked = _asked.filter(is_loudness)
	_asked.append({"message": message, "when": Time.get_ticks_msec(), "gone": maxf(_number(message.get("gone"), 0.0), 0.0)})
	if _asked.size() > MOST_ASKED:
		# Never a loudness, nor the piece with which it began, or a radio that comes later gets no music at all.
		var began := false
		for i in _asked.size():
			if not began and begins.call(_asked[i].message):
				began = true
			elif not is_loudness.call(_asked[i]):
				_asked.remove_at(i)
				break


# Whether these are the same piece, or two with a file in common.
func _is_alike(a: Variant, b: Variant) -> bool:
	var all: Variant = _play.get("data", {}).get("music")
	if is_same(a, b) or not all is Dictionary:
		return is_same(a, b)
	var files := files_of(all.get(b))
	return files_of(all.get(a)).any(func(file: String) -> bool: return file in files)


func _do(message: Dictionary, gone: float) -> void:
	if take == null or not _wishes.music:
		return
	var how := {"fade": clampf(_number(message.get("fade"), 2.0), 0.0, 60.0)}
	if gone >= 0.0:
		how["gone"] = gone
	match message.m:
		"next_track":
			take.next(how)
		"music_loudness":
			take.set_loudness(clampf(_number(message.get("loudness"), 100.0), 0.0, 100.0) / 100.0, how)
		"music":
			var name: String = message.music if message.get("music") is String and message.music != "" else "none"
			var after: bool = is_same(message.get("after"), true)
			var back: bool = is_same(message.get("back"), true)
			if name == "radio":
				# At the end of what plays, or at once. The mission's own music goes on unheard until something else is asked for.
				_lends = "after" if after and _lends != "now" else "now"
				take.lend(true, {"after": after})
				return
			if not back and _lends != "":
				after = after and _lends != "now"    # nobody waits for the end of a track that isn't heard
				_lends = ""
				take.lend(false)
			take.play(name, how.merged({"after": after, "back": back, "seed": absi(int(_number(message.get("seed"), 0.0))), "turn": clampi(int(_number(message.get("turn"), 0.0)), 0, 99)}))


# All music of the mission, as Radio wants it.
func _lists() -> Dictionary:
	var out := {}
	for name in SILENCE:
		out[name] = []
	var all: Variant = _play.get("data", {}).get("music")
	for name in all if all is Dictionary and _wishes.music else {}:
		var e: Dictionary = all[name] if all[name] is Dictionary else {}
		out[str(name)] = _list_of(e)
	return out


func _list_of(e: Dictionary) -> Dictionary:
	return {"songs": files_of(e).map(_sound), "shuffle": is_same(e.get("shuffle"), true), "once": is_same(e.get("once"), true), "loudness": clampf(_number(e.get("loudness"), 100.0), 1.0, 100.0) / 100.0,
		"fade": minf(_time(e.get("fade")), 60.0), "pause": minf(_time(e.get("pause")), 3600.0)}


## The maker changed an entry of the part `music`. If it plays, it goes on where it is.
func change(name: String, entry: Dictionary) -> void:
	_play.data.music[name] = entry
	if take != null:
		take.change_list(name, _list_of(entry))


func _sound(file: String) -> Object:
	if not _sounds.has(file):
		var how := {"title": title_of(file)}
		if _play.get("sound_clip") is Callable:
			how.merge(_play.sound_clip.call(file))
		_sounds[file] = radio.load_bytes(_play.sound_bytes.call(file) if _play.get("sound_bytes") is Callable else PackedByteArray(), how)
	return _sounds[file]


## The station that a scenario brings along: {name, songs: files, dial}, empty if there is none. `words`: (text) -> as the player reads it.
static func station_of(data: Variant, title: String, words: Callable) -> Dictionary:
	var s: Dictionary = data if data is Dictionary else {}
	var e: Dictionary = s.radio if s.get("radio") is Dictionary else {}
	if not e.get("station") is String or not s.get("music") is Dictionary:
		return {}
	var songs := files_of(s.music.get(e.station))
	if songs.is_empty():
		return {}
	var name: String = e.name.strip_edges() if e.get("name") is String else ""
	name = str(words.call(name)) if name != "" and words.is_valid() else name
	var out := {"name": (name if name != "" else title).left(LETTERS), "songs": songs, "shuffle": is_same(s.music[e.station].get("shuffle"), true), "dial": USUAL}
	if (e.get("dial") is float or e.get("dial") is int) and e.dial >= DIAL[0] and e.dial <= DIAL[1]:
		out["dial"] = snappedf(e.dial, 0.5)
	return out


## The files of an entry of the part `music`, each only if it is a text.
static func files_of(entry: Variant) -> Array:
	if not entry is Dictionary:
		return []
	return (entry.files if entry.get("files") is Array else [entry.get("file")]).filter(func(f: Variant) -> bool: return f is String and f != "").slice(0, 20)


## "media/02_night_convoy.ogg" is "Night convoy". A name that is only a number stays.
static func title_of(file: String) -> String:
	var name := file.get_file().get_basename().replace("_", " ").replace("-", " ").strip_edges()
	var bare := name.lstrip("0123456789").strip_edges()
	name = bare if bare != "" else name
	return (name.left(1).to_upper() + name.substr(1)).left(LETTERS)


# Whether any step in here hides the radio, so that the player is asked about it beforehand.
static func _hides(what: Variant, deep := 0) -> bool:
	if deep > 24:
		return false
	if what is Dictionary:
		return is_same(what.get("radio_widget"), "hidden") or what.values().any(func(one: Variant) -> bool: return _hides(one, deep + 1))
	return what is Array and what.any(func(one: Variant) -> bool: return _hides(one, deep + 1))


static func _number(value: Variant, usual: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else usual


# "1:30" is 90.
static func _time(value: Variant) -> float:
	if not value is String or not value.contains(":"):
		return maxf(_number(value, 0.0), 0.0)
	return maxf(value.get_slice(":", 0).to_float() * 60.0 + value.get_slice(":", 1).to_float(), 0.0)
