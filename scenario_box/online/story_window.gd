extends RefCounted
## The story of a battle in a window, wherever the battle is (docs/networked-story.md). The other half is story_battle.gd.
## Not switched on yet: matches go through story.gd and the lobby's notes, unless `STORY` in way_switch.gd is on (story_road.gd).
##
## Turns the board "story" and the news back into the messages that the screens know, in an order that makes sense, and brings
## a screen up to date that was cut off for a while. What comes in was written by another computer, so it goes through the
## same sieve as in story.gd. Knows neither the game nor what the messages travel on.

const STANDS := ["goal", "counter", "call", "mark", "sign"]
const AGAIN := 2.0                   # seconds until it asks once more what there is to see
const MOST_EARLY := 500              # news kept while the answer to that is on its way
const MOST_KEYS := 1000              # things on the board that a window looks at

signal show(message: Dictionary)     # for the screens
signal said_before(lines: Array)     # what was said before this window was there, or while it was cut off: {t, who or by, say, asked, name, side, with}
signal refused(why: String)          # an answer or a call didn't count
signal own_soldier(number: int)      # the soldier whom this player leads as their person, by his match number. -1: nobody (now)

var way                              # the window's side of the way: ask, want, board, board_changed, news, opened, closed
var rules: GDScript                  # story.gd
var music_so_far := Callable()       # () -> {name: seconds}: what has gone on since the briefing. Set it before `begin`

var _on := false
var _leads := false                  # this window's player leads the battle
var _sieve                           # one of story.gd, for what a screen may be told
var _n := -1                         # number of the last news that is shown. -1: not known yet what there is to see
var _early := []
var _asks := false                   # `story.here` is on its way
var _wait := 0.0
var _run := 0                        # answers to requests of an earlier battle don't count
var _whole := 0                      # nor does a whole picture from before the line broke: what came after it is lost
var _stood := {}                     # key -> message, as shown
var _new_here := true                # nothing of the board was shown yet
var _anew := false                   # the next board is a whole one, so what isn't on it is gone
var _line := {}
var _ask := {}
var _sounds := {}                    # number -> name
var _music := {}                     # what was heard of the music: kind and time
var _over := false
var _soldier := -1
var _through := []                   # what the sieve has just let through


func begin(scenario: Dictionary, leads := false) -> void:
	end()
	_on = true
	_leads = leads
	_run += 1
	_sieve = rules.new()
	_sieve.begin(scenario, 1)
	_sieve.show.connect(func(message: Dictionary) -> void: _through.append(message))
	way.board_changed.connect(_board_changed)
	way.news.connect(_news)
	way.opened.connect(_opened)
	way.closed.connect(_closed)
	way.want("story", true)
	if way.state().open:
		_opened()


func end() -> void:
	if not _on:
		return
	_on = false
	_whole += 1
	way.want("story", false)
	way.board_changed.disconnect(_board_changed)
	way.news.disconnect(_news)
	way.opened.disconnect(_opened)
	way.closed.disconnect(_closed)
	_sieve = null
	_leads = false
	_n = -1
	_early = []
	_asks = false
	_wait = 0.0
	_stood = {}
	_new_here = true
	_anew = false
	_line = {}
	_ask = {}
	_sounds = {}
	_music = {}
	_over = false
	_soldier = -1
	_through = []


## Real time. Only asks again when what there is to see didn't come.
func tick(seconds: float) -> void:
	if not _on or _n >= 0 or _asks or not way.state().open:
		return
	_wait -= seconds
	if _wait <= 0.0:
		_ask_what_there_is()


# --- What the player does -----------------------------------------------------------------------------------------

func choose(ask: int, choice: int) -> void:
	_request("story.choose", {"ask": ask, "choice": choice}, func(answer: Dictionary) -> void:
		# The question is still there, so the player can press once more. If it was heard all the same, only the first answer counts.
		if int(_ask.get("ask", -1)) == ask and not answer.get("code") in ["gone", "not_yours"]:
			show.emit(_ask))


func call_for(what: String) -> void:
	_request("story.call", {"call": what}, func(_answer: Dictionary) -> void: pass)


## Alone, a line can be ended for good.
func skip(talk: String, line: int) -> void:
	_request("story.skip", {"talk": talk, "line": line}, func(_answer: Dictionary) -> void: pass)


func set_pace(times: float) -> void:
	_request("story.pace", {"times": times}, func(_answer: Dictionary) -> void: pass)


func _request(what: String, with: Dictionary, failed: Callable) -> void:
	if not _on:
		return
	var run := _run
	way.ask(what, with, func(answer: Dictionary) -> void:
		if not _on or run != _run or answer.get("ok") == true:
			return
		failed.call(answer)
		if answer.get("code") != "over":
			refused.emit(str(answer.get("why", ""))))


# --- What comes in ------------------------------------------------------------------------------------------------------

func _opened() -> void:
	_anew = true
	_n = -1
	_early = []
	_asks = false
	_ask_what_there_is()


# What is on the screen stays there until it is known what has changed meanwhile.
func _closed(_why: String) -> void:
	_whole += 1
	_n = -1
	_early = []
	_asks = false
	_wait = 0.0


func _ask_what_there_is() -> void:
	_asks = true
	_wait = AGAIN
	_whole += 1
	var whole := _whole
	var with := {}
	if _leads and music_so_far.is_valid():
		var ran: Dictionary = music_so_far.call()
		if not ran.is_empty():
			with["music"] = ran
	way.ask("story.here", with, func(answer: Dictionary) -> void:
		if not _on or whole != _whole:
			return
		_asks = false
		if answer.get("ok") == true and rules._is_number(answer.get("n")) and answer.get("now") is Array:
			_bring_up_to_date(answer)
		elif answer.get("code") == "over":
			_over = true)


func _bring_up_to_date(answer: Dictionary) -> void:
	var now: Array = answer.now.slice(0, 500).map(_clean).filter(func(m: Dictionary) -> bool: return not m.is_empty())
	if answer.get("said") is Array and not answer.said.is_empty():
		said_before.emit(answer.said.slice(-300).filter(_is_said))
	# First away with what is over by now.
	var line: Array = now.filter(func(m: Dictionary) -> bool: return m.m == "line")
	if not _line.is_empty() and (line.is_empty() or not _same_line(line[0], _line)):
		_tell({"m": "line_end", "talk": _line.get("talk", ""), "line": _line.get("line", 1), "cut": true})
	var ask: Array = now.filter(func(m: Dictionary) -> bool: return m.m == "ask")
	if not _ask.is_empty() and (ask.is_empty() or int(ask[0].get("ask", 0)) != int(_ask.get("ask", 0))):
		_tell({"m": "answered", "ask": _ask.get("ask", 0), "choice": 0, "by": "nobody"})
	for n in _sounds.keys():
		if not now.any(func(m: Dictionary) -> bool: return m.m == "sound" and int(m.get("n", 0)) == n):
			_tell({"m": "sound_end", "sound": _sounds[n], "n": n, "fade": 0.0})
	# Music that is known goes on as it is. Otherwise the screen goes through all of it, up to now.
	var music: Array = now.filter(_is_music)
	var goes_on: bool = music.all(func(m: Dictionary) -> bool: return _music.has(_music_key(m)))
	for message in now:
		if message.m == "line" and _same_line(message, _line) or message.m == "ask" and not _ask.is_empty() \
				or message.m == "end" and _over or goes_on and _is_music(message):
			continue
		_tell(message)
	_n = int(answer.n)
	var early := _early
	_early = []
	for one in early:
		_one_news(one[0], one[1])


func _news(what: String, with: Dictionary) -> void:
	if what != "story.show" or not rules._is_number(with.get("n")):
		return
	if _n < 0:
		_early.append([int(with.n), with.get("show")])
		if _early.size() > MOST_EARLY:
			_early.pop_front()
		return
	_one_news(int(with.n), with.get("show"))


func _one_news(n: int, message: Variant) -> void:
	if n <= _n:                      # it was in the whole picture already
		return
	_n = n
	var clean := _clean(message)
	if not clean.is_empty() and not clean.m in STANDS:
		_tell(clean)


func _board_changed(board: String, keys: Array) -> void:
	if board != "story":
		return
	var all: Dictionary = way.board("story")
	if "you" in keys:
		_hear_who_i_am(all.get("you"))
	if _anew:                        # nobody says what went while the line was broken
		_anew = false
		_hear_who_i_am(all.get("you"))
		keys = keys + _stood.keys().filter(func(key: String) -> bool: return not all.has(key))
	for key in keys:
		if not key is String or not key.get_slice(" ", 0) in STANDS:
			continue
		var there: Variant = all.get(key)
		if there is Dictionary and not there.is_empty():
			if _stood.size() >= MOST_KEYS and not _stood.has(key):
				continue
			var message := _clean(there)
			if message.is_empty() or message.m != key.get_slice(" ", 0) or _stood.get(key) == message:
				continue
			_stood[key] = message
			# Words on the map that were there before this window are no news.
			show.emit(message.merged({"known": true}) if _new_here and message.m == "mark" else message)
		elif _stood.has(key):
			var gone: Dictionary = _stood[key]
			_stood.erase(key)
			var off := _taken_away(gone)
			if not off.is_empty():
				_sieve.hear(1, {"m": "story", "show": off})      # room for another one
				_through.clear()
				show.emit(off)
	if not keys.is_empty():
		_new_here = false


func _hear_who_i_am(you: Variant) -> void:
	var number := -1
	if you is Dictionary and rules._is_number(you.get("soldier")):
		number = int(clampf(you.soldier, -1.0, 1e9))
	if number != _soldier:
		_soldier = number
		own_soldier.emit(number)


# The engine never takes words off the map. It only puts new ones in their place.
static func _taken_away(message: Dictionary) -> Dictionary:
	match message.m:
		"goal", "counter", "call":
			return {"m": message.m, message.m: message.get(message.m), "state": "gone"}
		"sign":
			return {"m": "sign", "who": message.get("who"), "on": false}
	return {}


# Shows it, and remembers what is under way.
func _tell(message: Dictionary) -> void:
	match message.m:
		"line":
			_line = message
		"line_end":
			_line = {}
		"ask":
			_ask = message
		"answered":
			_ask = {}
		"sound":
			_sounds[int(message.get("n", 0))] = str(message.get("sound", ""))
		"sound_end":
			if message.has("n"):
				_sounds.erase(int(message.n))
			elif not message.has("place") and not message.has("at"):
				for n in _sounds.keys():
					if message.get("sound", "") in ["", _sounds[n]]:
						_sounds.erase(n)
		"end":
			_over = true
	if _is_music(message):
		# Nothing from before counts any more once a piece has begun at once.
		if message.m == "music" and not message.get("after", false) and not message.get("back", false):
			_music = {}
		_music[_music_key(message)] = true
	if _sounds.size() > 1000:
		_sounds.erase(_sounds.keys()[0])
	show.emit(message)


static func _is_music(message: Dictionary) -> bool:
	return message.m in ["music", "next_track", "music_loudness"]


static func _music_key(message: Dictionary) -> String:
	return "%s %.1f %s" % [message.m, message.get("t", 0.0), message.get("music", "")]


static func _same_line(a: Dictionary, b: Dictionary) -> bool:
	return a.get("talk") == b.get("talk") and int(a.get("line", 0)) == int(b.get("line", -1))


# --- The sieve -----------------------------------------------------------------------------------------------------------------

# What the screens may be told, or {}.
func _clean(message: Variant) -> Dictionary:
	if not message is Dictionary:
		return {}
	var t: Variant = message.get("t")
	if _leads and message.get("m") == "trouble":
		return {"m": "trouble", "text": str(message.get("text", "")).left(600)}
	_through.clear()
	_sieve.hear(1, {"m": "story", "show": message})
	if _through.is_empty():
		return {}
	var out: Dictionary = _through.pop_back()
	if rules._is_number(t):
		out["t"] = t
	if _leads and out.m == "end":
		if message.get("remember") is Dictionary and rules._fits(message.remember, "values"):
			out["remember"] = message.remember
		if message.get("warning") is String:
			out["warning"] = message.warning.left(600)
	return out


func _is_said(one: Variant) -> bool:
	return one is Dictionary and one.get("say") is String and rules._is_number(one.get("t")) \
		and ["who", "by", "asked", "name", "side"].all(func(key: String) -> bool: return one.get(key, "") is String and one.get(key, "").length() <= 600) \
		and (not one.has("with") or rules._fits(one["with"], "values"))
