extends RefCounted
## Carries the story during a match, as notes that Steam keeps beside each player in the lobby. No connection of our own
## is open then: Steam tells the whole game about every connection, and one that isn't the match's could disturb it.
## The host has a note for each guest, each guest has one for the host. A note holds everything the other one hasn't
## confirmed yet, so nothing gets lost when Steam leaves out a version in between.
## Everybody in the lobby could read these notes with a tool of their own, so nothing private belongs in them.

const RUN := "sbx_run"               # on the lobby: a new word for each match, so that old notes don't count
const CLOCK := "sbx_clock"           # on the host: battle time and how fast it runs
const NOTE := "sbx_note"             # on a guest. On the host with the guest's number behind it
const EVERY := 0.5                   # seconds between two versions of a note
# Letters in all notes of this computer together. Steam takes 8,192 bytes, and whether that is for each mark or for all of
# a player's marks isn't clear from its papers. So the notes for several guests share it.
const MOST := 7000
const PART := 650                    # longer messages are sent in parts. So small that one for each of nine guests fits into MOST
const MOST_PARTS := 128 * 1024       # of one message, as in letters.gd
const MOST_WAITING := 2 * MOST
const AT_ONCE := 4                   # messages of one note in a frame. The rest follows in the next ones: each may change the screen
const OFF := 0.5                     # seconds that the others' clocks may be wrong
const CLOCK_AGAIN := 10.0

var lobby                            # game/lobby.gd
var letters                          # send/letters.gd
var may_talk: Callable               # (id) -> bool
var heard: Callable                  # (from, message)
var clock: Callable                  # (time, speed), on a guest

var _on := false
var _host := 0                       # 0: we are the host
var _run := ""
var _lines := {}                     # id -> see _new_line
var _clock_seen := ""
var _time := 0.0
var _told := [0.0, 0.0]              # what the others' clocks go by: time, speed
var _told_ago := INF
var _looked := [0.0, INF]            # the host's last look at its own clock: time, seconds ago
var _old := []                       # marks of the last match that still hold a note


## On the host, before the match opens.
func begin_host() -> void:
	end()
	for key in _old:
		lobby.set_my_mark(key, "")
	_old = []
	_on = true
	_run = "%08x" % randi()
	lobby.set_mark(RUN, _run)


## On a guest, on the way in.
func begin_guest(host: int) -> void:
	end()
	_on = true
	_host = host


## The host's last notes stay until the next match, so that everybody still gets how this one ended.
func end() -> void:
	if not _on:
		return
	if _host == 0:
		for id in _lines:
			lobby.set_my_mark(_mine(id), _note(_lines[id]))
			_old.append(_mine(id))
	else:
		lobby.set_my_mark(NOTE, "")
	_on = false
	_host = 0
	_run = ""
	_lines = {}
	_clock_seen = ""
	_time = 0.0
	_looked = [0.0, INF]
	_told = [0.0, 0.0]
	_told_ago = INF


## False: not now, try again later.
func post(to: int, message: Dictionary) -> bool:
	if not _on or not _lines.has(to) or not may_talk.call(to):
		return false
	var line: Dictionary = _lines[to]
	var waiting := 0
	for part in line.out:
		waiting += part.length()
	if waiting > MOST_WAITING:
		return false
	var text: String = letters.text(message).slice(1).get_string_from_ascii()
	while text.length() > PART:
		line.out.append("+" + text.left(PART))
		text = text.substr(PART)
	line.out.append("." + text)
	line.changed = true
	return true


## For how many seconds something has been on its way to them, without a sign that it came.
func waits(id: int) -> float:
	return _lines[id].since if _lines.has(id) else 0.0


## Whether this player is in the battle, on the host.
func has(id: int) -> bool:
	return _lines.has(id)


## The host's battle time, every frame.
func set_time(time: float) -> void:
	_time = time


## `people`: everybody else in the lobby.
func tick(seconds: float, people: Array) -> void:
	if not _on:
		return
	if _host == 0:
		_tick_clock(seconds)
		for id in people:
			if may_talk.call(id):
				_meet(id)
		for id in _lines.keys():
			if not id in people or not may_talk.call(id):
				_lines.erase(id)
				lobby.set_my_mark(_mine(id), "")
	else:
		# A new word means another match than the one we came for, or that we heard of ours only now.
		var run: String = lobby.mark(RUN)
		if run != "" and run != _run and run.length() <= 16:
			_run = run
			_lines = {_host: _new_line("%s.%08x" % [run, randi()])}
		if _lines.is_empty() or not may_talk.call(_host):
			return
		_read(_host, lobby.mark_of(_host, "%s%d" % [NOTE, lobby.me()]))
		_read_clock()
	for id in _lines:
		var line: Dictionary = _lines[id]
		line.wait -= seconds
		line.since = 0.0 if line.out.is_empty() else line.since + seconds
		if line.changed and line.wait <= 0.0:
			line.changed = false
			line.wait = EVERY
			lobby.set_my_mark(_mine(id), _note(line))


func _mine(id: int) -> String:
	return NOTE + str(id) if _host == 0 else NOTE


# `name`: the guest makes it up on the way in, and both put it on their notes. So whoever comes in again begins anew.
func _new_line(name: String) -> Dictionary:
	return {"name": name, "out": [], "first": 1, "got": 0, "part": "", "seen": "", "changed": true, "wait": 0.0, "since": 0.0}


# The host's look at a guest's note.
func _meet(id: int) -> void:
	var text: String = lobby.mark_of(id, NOTE)
	var name := text.get_slice("\n", 0).get_slice(" ", 0)
	if name.length() > 32 or not name.begins_with(_run + "."):
		if text == "" and _lines.has(id):          # out of the battle, but still in the lobby
			_lines.erase(id)
			lobby.set_my_mark(_mine(id), "")
		return
	if not _lines.has(id) or _lines[id].name != name:
		_lines[id] = _new_line(name)
		for other in _lines:                       # each has less room now
			_lines[other].changed = true
	_read(id, text)


# First line: name, the last part that came from the other one, number of the first part here. Then one part a line.
func _note(line: Dictionary) -> String:
	var text := "%s %d %d" % [line.name, line.got, line.first]
	var most := maxi(MOST / maxi(_lines.size(), 1), PART + 100)
	for part in line.out:
		if text.length() + part.length() + 1 > most:
			break
		text += "\n" + part
	return text


func _read(from: int, text: String) -> void:
	var line: Dictionary = _lines[from]
	if text == line.seen or text.length() > 8192:
		return
	line.seen = text
	var parts := text.split("\n")
	var head := parts[0].split(" ")
	if head.size() != 3 or head[0] != line.name or not _is_count(head[1]) or not _is_count(head[2]):
		return
	var confirmed := head[1].to_int()
	while line.first <= confirmed and not line.out.is_empty():
		line.out.pop_front()
		line.first += 1
		line.changed = true
		line.since = 0.0
	var count := 0
	for i in range(1, parts.size()):
		var number := head[2].to_int() + i - 1
		if number <= line.got:
			continue
		if number != line.got + 1:
			return
		line.got = number
		line.changed = true
		line.part += parts[i].substr(1)
		if line.part.length() > MOST_PARTS:
			line.part = ""
		if parts[i].begins_with("."):
			var message: Dictionary = letters.read(PackedByteArray([letters.TEXT]) + line.part.to_utf8_buffer())
			line.part = ""
			if not message.is_empty():
				heard.call(from, message)
				if not _lines.has(from) or not is_same(_lines[from], line):      # it ended the match
					return
				count += 1
				if count == AT_ONCE:
					line.seen = ""
					return


static func _is_count(text: String) -> bool:
	return text.length() <= 9 and text.is_valid_int() and text.to_int() >= 0


# --- The clock ------------------------------------------------------------------------------------------------

# The others' clocks go on by themselves. The host writes only when they would be wrong.
func _tick_clock(seconds: float) -> void:
	_told_ago += seconds
	_looked[1] += seconds
	if _looked[1] < EVERY:
		return
	var speed := clampf((_time - _looked[0]) / _looked[1], 0.0, 10.0) if _looked[1] < INF else 1.0
	_looked = [_time, 0.0]
	if _told_ago < CLOCK_AGAIN and absf(_told[0] + _told[1] * _told_ago - _time) <= OFF:
		return
	_told = [_time, speed]
	_told_ago = 0.0
	lobby.set_my_mark(CLOCK, "%s %.2f %.2f" % [_run, _time, speed])


func _read_clock() -> void:
	var text: String = lobby.mark_of(_host, CLOCK)
	if text == _clock_seen or text.length() > 60:
		return
	_clock_seen = text
	var p := text.split(" ")
	if p.size() == 3 and p[0] == _run and p[1].is_valid_float() and p[2].is_valid_float() and absf(p[1].to_float()) < 1e9:
		clock.call(p[1].to_float(), clampf(p[2].to_float(), 0.0, 10.0))
