extends Node
## Shows a talk over the editor as players see it in a battle: the same screen, faces, times and recordings, and its question at the
## end. It changes nothing. The battle isn't there, so nobody is dead and every line is said.

const REST := 2.5                # seconds that the last thing stays

var window: CanvasLayer
var talk := ""                   # the one that is playing, "" for none

var _screen: CanvasLayer
var _lines := []
var _at := -1
var _until := 0.0
var _now := 0.0
var _asks := false


func _ready() -> void:
	set_process(false)


func is_on() -> bool:
	return talk != ""


## Plays it from this line on, or stops it if it plays already.
func play(id: String, from := 0) -> void:
	var again: bool = talk == id
	stop()
	var e: Variant = window.mission.entry(id)
	if again or not e is Dictionary:
		return
	_lines = (e.lines if e.get("lines") is Array else []).filter(func(l: Variant) -> bool: return l is Dictionary)
	talk = id
	if _lines.any(window._mission_sheet.talking.has_noises) or _lines.any(window._mission_sheet.talking.is_used):
		window.heard.wanted()
	_screen = window.scripts["screens/talk.gd"].new()
	_screen.look = window.look
	_screen.portrait_script = window.scripts["screens/portrait.gd"]
	add_child(_screen)
	_screen.layer = window.layer + 1
	_screen.skipped.connect(func(_talk: String, _line: int) -> void: _next())
	_screen.answered.connect(_answered)
	_now = 0.0
	_at = from - 1
	set_process(true)
	_next()


## The next line, or the end.
func go_on() -> void:
	if _asks:
		_answered(0, _usual())
	else:
		_next()


func stop() -> void:
	if talk == "":
		return
	talk = ""
	_asks = false
	set_process(false)
	window.sound.let_go()
	_screen.queue_free()
	_screen = null


func _process(seconds: float) -> void:
	_now += seconds
	_screen.tick(_now)
	if window.mission.entry(talk) == null:
		stop()
	elif _now >= _until and not (window.sound.is_talking() and not _asks):
		go_on()


func _next() -> void:
	window.sound.let_go()
	_screen.end_line()
	_at += 1
	if _at < _lines.size():
		_show(_lines[_at])
		return
	var ask: Variant = window.mission.entry(talk).get("then_ask") if window.mission.entry(talk) is Dictionary else null
	if ask is Dictionary and not _asks and _at == _lines.size() and ask.get("choices") is Array and not ask.choices.is_empty():
		_asks = true
		_until = _now + maxf(3.0, _seconds(ask.get("within")))
		_screen.show_ask({"ask": 1, "text": window.mission.read(ask.get("text", "")), "until": _until, "default": _usual(),
			"choices": ask.choices.slice(0, 6).map(func(c: Variant) -> String: return window.mission.read(c.get("say", "")) if c is Dictionary else "")})
		return
	stop()


func _show(line: Dictionary) -> void:
	var mission: RefCounted = window.mission
	var who: Variant = line.get("who")
	var person: Variant = mission.entry("people." + str(who)) if who is String else null
	if not person is Dictionary:
		person = {}
	var text: String = mission.read(line.get("say", ""))
	var long: float = window._mission_sheet.talking.lasts(line, text)
	_until = _now + clampf(long, 0.5, 180.0)
	var files: RefCounted = window.files
	var by: String = str(line.get("by", "radio"))
	var at := PackedFloat32Array()
	var talking: RefCounted = window._mission_sheet.talking
	if talking.has_noises(line):
		at = talking.play(line, window.look.plain(text, 600), _until - _now)
	_screen.show_line({"talk": talk, "line": _at + 1, "name": mission.shown("person", who) if who is String else "", "text": window.look.plain(text, 600), "colour": window.look.OURS if person.get("side", "") in mission.led_by_players() else window.look.THEIRS,
		"soldier": person.get("soldier") is bool and person.soldier, "picture": window.look.face(files.media_reader, files.pack_reader(), person.get("picture")), "by": by, "at": at, "seconds": _until - _now})
	if talking.is_used(line):
		window.sound.volumes.voices = 100.0
		window.sound.say_line(window.heard.of(files.media_reader).sound(files.pack_reader(), line.voice), by, 0.0, false)


# What follows an answer is in triggers, so it only says which.
func _answered(_ask: int, choice: int) -> void:
	_asks = false
	_screen.close_ask()
	var after: Array = window.quick.after_answer(talk, choice - 1) if choice > 0 else []
	_screen.show_notice(window._say("listen.then", {"what": ", ".join(after.map(window.mission.title))}) if not after.is_empty() else window._say("listen.nothing"), window.look.ACCENT, REST)
	_at = _lines.size()
	_until = _now + REST


func _usual() -> int:
	var choices: Array = window.mission.entry(talk).then_ask.choices
	for i in choices.size():
		if choices[i] is Dictionary and window.mission._yes(choices[i].get("otherwise")):
			return i + 1
	return 0


static func _seconds(time: Variant) -> float:
	return clampf(float(time.get_slice(":", 0)) * 60.0 + float(time.get_slice(":", 1)), 0.0, 60.0) if time is String and time.contains(":") else 10.0
