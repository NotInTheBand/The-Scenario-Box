extends SceneTree
# Tests of a battle in a second program (docs/second-program.md): what the two halves say to each other, over a made-up line and
# without the game. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/second.gd

const HOME := "res://scenario_box/"

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

## One end of the match. The battle is 1, the window 2.
class Wire extends RefCounted:
	var other
	var me := 1
	var heard := Callable()
	var works := true
	var on_way := []
	func open(f: Callable) -> String:
		heard = f
		return "" if works else "There is no match."
	func is_open() -> bool: return works and heard.is_valid()
	func close() -> void: heard = Callable()
	func peers() -> Dictionary: return {other.me: 0} if works and other.works else {}
	func send(_peer: int, bytes: PackedByteArray, _sure: bool) -> void:
		if is_open(): other.on_way.append(bytes)
	func arrive() -> void:
		var now := on_way
		on_way = []
		for bytes in now:
			if is_open(): heard.call(other.me, bytes)

## The game's starter in the second program.
class Starter extends RefCounted:
	var window := false
	func window_is_in() -> bool: return window

## battle.gd over there: it notes what it hears.
class Battle extends Node:
	signal told(message: Dictionary)
	signal ticked(time: float)
	var second := Starter.new()
	var said_so_far := Callable()
	var music_began := Callable()
	var log_line := Callable()
	var heard := []
	var begun := 0
	var reads := true
	var stuck := false
	var saves := false
	func prepare_second(_start: Dictionary) -> bool:
		if not reads: told.emit({"m": "problem", "text": "This scenario has mistakes.", "found": []})
		return reads
	func begin_second() -> void:
		begun += 1
		told.emit({"m": "loading", "part": "works", "share": 0.6})
		if not stuck: told.emit({"m": "ready"})
	var again := true
	func can_again() -> bool: return again
	func again_needs_map() -> String: return needs_map
	var needs_map := ""
	func hear(message: Dictionary) -> void:
		heard.append(message)
		if message.m == "again":
			told.emit({"m": "line", "say": "of the last battle"})
			if stuck: return
			for m in [{"m": "left", "then": "again"}, {"m": "loading", "part": "works", "share": 0.6}, {"m": "ready"}]:
				told.emit(m)
	func may_save() -> bool: return saves
	func scenario() -> Dictionary: return {"seats": {"boss": {"side": "blue"}}}

## The window as a guest (game/joined.gd).
class Guest extends Node:
	var in_story := []
	var anew := 0
	func begin_anew() -> void: anew += 1
	func hear(message: Dictionary) -> bool: return message.m == "ruins"
	func where(what: String, n: String): return [what, n]
	func leave() -> void: pass

var _failed := 0
var _catcher := Catcher.new()


func _load(path: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = FileAccess.get_file_as_string(HOME + path)
	return s if s.reload() == OK else null


func _init() -> void:
	OS.add_logger(_catcher)
	for test in ["_talk", "_stranger", "_early", "_strange", "_silent", "_stuck", "_again", "_broken", "_ahead"]:
		var had := _catcher.errors.size()
		call(test)
		for e in _catcher.errors.slice(had):
			_is(false, "%s: %s" % [test, e])
	print("All passed." if _failed == 0 else "%d failed." % _failed)
	quit(0 if _failed == 0 else 1)


func _is(good: bool, what: String) -> void:
	if not good:
		_failed += 1
		print("FAILED: " + what)


# Both halves. {"battle", "there", "here", "told", "ticks", "wires"}
func _pair(reads := true) -> Dictionary:
	var a := Wire.new()
	var b := Wire.new()
	b.me = 2
	a.other = b
	b.other = a
	var battle := Battle.new()
	battle.reads = reads
	var there: Node = _load("online/second_battle.gd").new()
	var ears: RefCounted = _load("online/joining.gd").new()
	ears.setup(_load, func(): return a)
	there.setup(battle, ears)
	var here: Node = _load("online/second_window.gd").new()
	here.guest = Guest.new()
	var mouth: RefCounted = _load("online/joining.gd").new()
	mouth.setup(_load, func(): return b)
	here.listen(mouth)
	here.log_line = func(text: String) -> void: print("  note: " + text)
	var out := {"battle": battle, "there": there, "here": here, "told": [], "ticks": [], "wires": [a, b]}
	here.told.connect(func(m): out.told.append(m))
	here.ticked.connect(func(t): out.ticks.append(t))
	return out


func _run(p: Dictionary, seconds := 2.0) -> void:
	for i in int(seconds / 0.05):
		p.there._process(0.05)
		p.here.joining.tick(0.05)       # online.gd does it in the game
		p.here._process(0.05)
		for w in p.wires:
			w.arrive()


func _drop(p: Dictionary) -> void:
	p.here.guest.free()
	for n in ["there", "here"]:
		p[n].joining.let_go()
	for n in ["battle", "there", "here"]:
		p[n].free()
	p.wires[0].other = null


func _kinds(p: Dictionary) -> Array:
	return p.told.map(func(m): return m.m)


# From the start to the end, as main.gd would go through it.
func _talk() -> void:
	var p := _pair()
	p.there.prepare({"seal": p.here.way.seal(), "start": {"seat": "boss", "pack": "x", "scenario": "y"}})
	_run(p)
	_is(p.battle.begun == 0, "nothing is placed before the window is in")
	p.battle.second.window = true
	p.here.start()
	_run(p)
	_is(p.battle.begun == 1 and _kinds(p) == ["loading", "ready"], "the window hears how it is set up, from the beginning: %s" % [_kinds(p)])
	p.here.hear({"m": "begin"})
	_run(p, 0.5)
	_is(p.battle.heard == [{"m": "begin"}], "the briefing's button arrives once: %s" % [p.battle.heard])
	p.battle.saves = true
	for i in 30:
		p.battle.ticked.emit(i * 0.1)
		_run(p, 0.1)
	_is(p.ticks.size() > 20 and p.here.may_save, "battle time, and that it may be saved: %d, %s" % [p.ticks.size(), p.here.may_save])
	p.told.clear()
	p.battle.told.emit({"m": "goal", "goal": "bridge", "state": "open", "have": 1, "need": 3, "with": {"name": &"Quill"}, "spot": Vector3(1, 2, 3)})
	p.battle.told.emit({"m": "paused", "on": true})
	p.battle.told.emit({"m": "ruins", "fell": "{}"})
	p.battle.told.emit({"m": "line", "say": "Grüße"})
	_run(p, 0.5)
	_is(_kinds(p) == ["goal", "line"], "a goal and a line, in order. The pause and what is for the land don't reach the screens: %s" % [_kinds(p)])
	_is(p.told[0].spot == [1.0, 2.0, 3.0] and p.told[0]["with"] == {"name": "Quill"} and p.told[1].say == "Grüße", "nothing is lost on the way: %s" % [p.told])
	p.here.hear({"m": "save", "slot": "2"}, {"said": [{"time": 1.0, "name": "A", "text": "b", "colour": Color.RED}]})
	_run(p, 0.5)
	_is(p.battle.heard[-1].m == "save", "the save arrives")
	var said: Array = p.battle.said_so_far.call()
	_is(said.size() == 1 and said[0].get("colour") is Color, "with what was said so far, in its shape for a save: %s" % [said])
	_drop(p)


# The scenario can't be read over there: the reason waits until somebody can hear it.
func _early() -> void:
	var p := _pair(false)
	p.there.prepare({"seal": p.here.way.seal(), "start": {}})
	_run(p)
	p.battle.second.window = true
	p.here.start()
	_run(p)
	_is(p.battle.begun == 0 and _kinds(p) == ["problem"], "the reason arrives, and nothing is set up: %s" % [_kinds(p)])
	_drop(p)


# Only what the battle knows from its own window gets through.
func _strange() -> void:
	var p := _pair()
	p.there.prepare({"seal": p.here.way.seal(), "start": {"seat": "boss"}})
	p.battle.second.window = true
	p.here.start()
	_run(p)
	var answers := []
	for with in [{}, {"message": "begin"}, {"message": {"m": "start"}}, {"message": {"m": 5}}, {"message": {"m": "leave"}}]:
		p.here.way.ask("battle.hear", with, func(a): answers.append(a.get("ok")))
	p.here.way.ask("battle.other", {}, func(a): answers.append(a.get("ok")))
	_run(p)
	_is(answers == [false, false, false, false, false, false] and p.battle.heard.is_empty(), "nothing strange reaches the battle: %s, %s" % [answers, p.battle.heard])
	_drop(p)


# Another program on this PC that doesn't know the word for this battle, before the player's window and after it.
func _stranger() -> void:
	var p := _pair()
	p.there.prepare({"seal": p.here.way.seal(), "start": {"seat": "boss"}})
	p.battle.second.window = true
	p.here._on = true
	p.here.joining.begin_window({})      # as a friend's window begins
	_run(p, 5.0)
	_is(p.told.is_empty() and p.there.way.windows().is_empty() and p.battle.begun == 0, "without the secret nobody is let in, and nothing begins: %s" % [p.told])
	var right: PackedByteArray = p.here.way._secret
	p.here.way.seal()                    # another secret than the battle has the seal of
	p.here.start()
	_run(p, 5.0)
	_is(p.told.is_empty() and p.there.way.windows().is_empty(), "nor with a wrong one")
	p.here.way._secret = right
	p.here.start()
	_run(p, 5.0)
	_is(_kinds(p) == ["loading", "ready"], "the player's own window is, and hears everything: %s" % [_kinds(p)])
	var alone := []
	p.there.left_alone.connect(func(): alone.append(1))
	p.here.joining.end()
	_run(p, 200.0)
	_is(alone.is_empty(), "without its window the battle waits a while")
	_run(p, 100.0)
	_is(alone.size() == 1, "then its program ends: %s" % [alone])
	_drop(p)
	p = _pair()
	p.there.prepare({"start": {"seat": "boss"}})             # handed over without one
	p.battle.second.window = true
	p.here.start()
	_run(p, 5.0)
	_is(p.told.is_empty(), "no seal at all lets nobody in either")
	_drop(p)


# It says that it loads, and then nothing more.
func _stuck() -> void:
	var p := _pair()
	p.there.prepare({"seal": p.here.way.seal(), "start": {}})
	p.battle.second.window = true
	p.battle.stuck = true
	p.here.start()
	_run(p, 200.0)
	_is(_kinds(p) == ["loading"], "it gets its time: %s" % [_kinds(p)])
	_run(p, 200.0)
	_is(_kinds(p) == ["loading", "problem"], "but not for ever: %s" % [_kinds(p)])
	_drop(p)


# "Play again" in the program that is running already, and every way on which it can't be done there.
func _again() -> void:
	var p := _pair()
	var slow := [0]
	var otherwise := func() -> void: slow[0] += 1
	p.there.prepare({"seal": p.here.way.seal(), "start": {"seat": "boss"}})
	p.battle.second.window = true
	p.here.start()
	p.here.again({"m": "again"}, otherwise)
	_run(p)
	_is(p.battle.heard.is_empty(), "while it is still set up, nothing begins anew")
	p.battle.saves = true
	p.battle.ticked.emit(50.0)
	_run(p, 0.5)
	p.here.hear({"m": "save"}, {"said": [{"text": "old"}]})
	_run(p, 0.5)
	p.told.clear()
	p.ticks.clear()
	p.here.again({"m": "again", "level": "hard", "fresh": true}, otherwise)
	p.here.again({"m": "again"}, otherwise)
	_run(p)
	_is(p.battle.heard.filter(func(m): return m.m == "again") == [{"m": "again", "level": "hard"}], "it is asked once, with the level: %s" % [p.battle.heard])
	_is(_kinds(p) == ["left", "loading", "ready"], "the screens hear nothing more of the last battle, and then the new one: %s" % [_kinds(p)])
	_is(p.battle.begun == 1 and p.here.guest.anew == 1 and p.here.time == 0.0 and p.there.way.windows().size() == 1, "the same program and the same window, which has cleared up")
	_is(p.battle.said_so_far.call().is_empty(), "nothing said in the last battle gets into a save of this one")
	p.battle.ticked.emit(0.1)
	_run(p, 0.5)
	_is(p.ticks == [0.1] and p.here.may_save, "the time begins anew, and it may be saved: %s" % [p.ticks])
	# Something the story needs came down.
	p.told.clear()
	p.battle.needs_map = "down"
	p.battle.ticked.emit(3.0)
	_run(p, 0.5)
	_is(p.here.needs_map == "down" and _kinds(p).is_empty(), "the window knows that a new map is needed, and the screens hear no message")
	p.battle.needs_map = ""
	p.battle.told.emit({"m": "end", "result": "won"})
	_run(p, 0.5)
	_is(p.here.needs_map == "" and _kinds(p) == ["end"], "at the end it is asked anew: %s" % [_kinds(p)])
	# It can't be done over there.
	p.told.clear()
	p.battle.again = false
	p.here.again({"m": "again"}, otherwise)
	_run(p)
	_is(slow[0] == 1 and _kinds(p).is_empty(), "then it goes the slow way, once: %s, %s" % [slow, _kinds(p)])
	_drop(p)
	# It doesn't answer, or says nothing of a new beginning.
	p = _pair()
	p.there.prepare({"seal": p.here.way.seal(), "start": {}})
	p.battle.second.window = true
	p.here.start()
	_run(p)
	p.battle.stuck = true
	p.told.clear()
	p.here.again({"m": "again"}, otherwise)
	_run(p, 10.0)
	_is(slow[0] == 1, "it gets its time")
	_run(p, 10.0)
	_is(slow[0] == 2 and _kinds(p).is_empty(), "and then it goes the slow way, without a word about it: %s, %s" % [slow, _kinds(p)])
	_drop(p)
	# The player leaves meanwhile.
	p = _pair()
	p.there.prepare({"seal": p.here.way.seal(), "start": {}})
	p.battle.second.window = true
	p.here.start()
	_run(p)
	p.battle.stuck = true
	p.here.again({"m": "again"}, otherwise)
	p.here.leave()
	p.here._guest_told({"m": "left"})
	_run(p, 30.0)
	_is(slow[0] == 2, "whoever leaves doesn't get a new battle: %s" % [slow])
	_drop(p)


# The line breaks and comes back. What was on its way is lost with it, and has to come all the same, once and in order.
func _broken() -> void:
	for how in ["for a moment", "with news on its way", "for long"]:
		var p := _pair()
		p.there.prepare({"seal": p.here.way.seal(), "start": {"seat": "boss"}})
		p.battle.second.window = true
		p.here.start()
		_run(p)
		p.told.clear()
		p.battle.told.emit({"m": "line", "say": "0"})
		_run(p, 0.5)
		p.battle.told.emit({"m": "line", "say": "1"})
		if how != "for a moment":
			p.there._process(0.05)
			for w in p.wires:
				w.on_way = []
		for w in p.wires:
			w.works = false
		for i in 3:
			p.battle.told.emit({"m": "line", "say": str(2 + i)})
			_run(p, 20.0 if how == "for long" else 1.0)
		for w in p.wires:
			w.works = true
		p.battle.told.emit({"m": "line", "say": "5"})
		_run(p, 5.0)
		p.battle.told.emit({"m": "end"})
		_run(p, 1.0)
		_is(p.told.map(func(m): return m.get("say", m.m)) == ["0", "1", "2", "3", "4", "5", "end"], "nothing is missing after the line was gone %s: %s" % [how, p.told])
		_drop(p)


# A second program that never says a word.
func _silent() -> void:
	var p := _pair()
	p.here.start()
	_run(p, 40.0)
	_is(p.told.is_empty(), "it gets its time")
	_run(p, 30.0)
	_is(_kinds(p) == ["problem"], "then it is given up, once: %s" % [_kinds(p)])
	_drop(p)


# The game's own way to start a program ahead, as far as second.gd uses it.
class Ahead extends RefCounted:
	var pid := -1
	var line = null
	var _up := false
	var _look := 0.0
	var _from_ms := 0
	var _set := {}
	var enough := true
	var now := {"quality": 1}
	var starts := 0
	var gone := []
	var split: GDScript
	var was_on := []
	func _may() -> bool:
		was_on.append(split.on)
		return enough
	func _start(_page: String) -> void:
		starts += 1
		pid = OS.get_process_id()
		_from_ms = Time.get_ticks_msec()
		_set = now
	func let_go(why: String) -> void:
		gone.append(why)
		pid = -1
	func settings(_game) -> Dictionary: return now

class Field extends RefCounted:
	var split: GDScript
	func script(_path: String) -> GDScript: return split
	func missing(_a, _b, _c) -> Array: return []
	func game(): return null


# The second program starts while the player is on the page, once, and waits.
func _ahead() -> void:
	var second: RefCounted = _load("game/second.gd").new()
	var f := Field.new()
	f.split = GDScript.new()
	f.split.source_code = "extends RefCounted\nstatic var i = null\nstatic var on := false\nvar ahead\n"
	f.split.reload()
	f.split.i = f.split.new()
	var a := Ahead.new()
	a.split = f.split
	f.split.i.ahead = a
	second.field = f
	second.runs = func(_pid: int) -> bool: return true
	second.keep_ahead()
	_is(a.starts == 1 and a._look > 1.0 and a.was_on == [true] and f.split.on == false, "one starts, and the game's own switch is as before: %s" % [a.was_on])
	_is(not second.waits(), "it still starts, so the player reads that this takes longer")
	a._up = true
	_is(second.waits(), "now it only waits for its battle")
	a._look = 0.0
	second.keep_ahead()
	_is(a.starts == 1 and a._look > 1.0, "it is kept while the page is open")
	a.pid = -1                           # the battle took it
	second.keep_ahead()
	_is(a.starts == 1, "no second one for the same visit")
	second.forget_ahead()
	second.keep_ahead()
	_is(a.starts == 2, "one more on the next visit")
	a.now = {"quality": 2}
	second.keep_ahead()
	_is(a.gone.size() == 1, "changed settings: that one is of no use any more")
	second.forget_ahead()
	a.enough = false
	second.keep_ahead()
	_is(a.starts == 2 and a.pid == -1, "too little memory: none starts")
	f.split.i.ahead = null
	_is(not second.waits(), "nobody waits where the game can't do it")
	second.keep_ahead()                  # an older or newer game without it
	f.split.i = null
