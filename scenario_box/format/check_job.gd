extends RefCounted
## Reads and checks one pack on a processor core of its own, because a big one takes many seconds and the game has to go on.
## `reader` and `checker` belong to that core until `is_done()`. Nobody may look into them before.

var folder := ""
var reader: RefCounted
var checker: RefCounted
var good := false            # the pack could be opened. What is wrong with it is in `reader.found` either way
var stopped := false         # it was given up, so it says nothing about the pack

var _thread: Thread


## `absent`: voices and pictures that may be missing, see reader.gd.
func begin(from: String, absent: Array, words_list: Dictionary, load_part: Callable) -> void:
	folder = from
	reader = load_part.call("format/reader.gd").new()
	reader.words_list = words_list
	reader.absent = absent
	# `with_pieces` stays off: with it the checker looks through sounds in media.gd, which keeps tables for the whole Box.
	# Everything that loads a script happens here. The other core only reads files and compares.
	checker = load_part.call("format/checker.gd").new()
	checker.setup(reader, load_part)
	_thread = Thread.new()
	if _thread.start(_run.bind(reader, checker, folder), Thread.PRIORITY_LOW) != OK:
		_thread = null
		_finish(_run(reader, checker, folder))


func is_done() -> bool:
	if _thread != null and not _thread.is_alive():
		var opened = _thread.wait_to_finish()
		_thread = null
		_finish(opened)
	return _thread == null


## Gives up. It ends a moment later, and until then somebody has to keep this object.
func stop() -> void:
	if reader == null:
		return
	stopped = true
	if _thread == null:
		return close()
	reader.stopped = true
	reader = null
	checker = null


## Nobody needs the pack any more. Freeing a big one takes up to half a second, so that happens on the other core as well, unless
## somebody else still uses it. Until `is_done()` somebody has to keep this object.
func close() -> void:
	if reader == null or _thread != null:
		return
	stopped = true
	_thread = Thread.new()
	if _thread.start(_nothing.bind([reader, checker]), Thread.PRIORITY_LOW) != OK:
		_thread = null
	reader = null
	checker = null


## What keeps this scenario from being played, as {file, text}. Empty if nothing does.
func wrong(scenario: String) -> Array:
	return checker.stops(scenario) if good else reader.found


func _finish(opened) -> void:
	if stopped:
		return
	good = opened == true
	if not good and reader.found.is_empty():
		reader.say("error", "", "", "This pack couldn't be checked.")


static func _run(r: RefCounted, c: RefCounted, from: String) -> bool:
	if not r.open(from):
		return false
	c.check()
	return true


static func _nothing(_them: Array) -> bool:
	return false


# A thread may not outlive what it works on, for example when the mod is switched off meanwhile.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _thread != null:
		if reader != null:
			reader.stopped = true
		_thread.wait_to_finish()
