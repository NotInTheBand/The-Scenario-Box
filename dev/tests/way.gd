extends SceneTree
# Tests of online/way_*.gd: requests, answers, boards, news and hints between windows and the battle, over a made-up line that is
# slow, breaks and comes back, and with a window in the same process. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/way.gd [-- part of a test's name]

const HOME := "res://scenario_box/"
const STEP := 0.05

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

## The line of a match. The battle is 1, windows have larger numbers. What is sure comes in order, the rest may get lost.
class Wire extends RefCounted:
	static var clock := 0.0
	var all: Dictionary              # number -> Wire
	var ids := {}                    # on the battle's: number -> id
	var me := 1
	var heard := Callable()
	var works := true
	var speed := 0.0                 # bytes in a second that this end can send, 0: no limit
	var takes := 0.04                # seconds on the way
	var loses := 0.0                 # share of what isn't sure
	var drops := 0.0                 # share of what is sure and vanishes all the same
	var luck: RandomNumberGenerator
	var sent := 0
	var busy := 0.0                  # until when this end is still sending
	var behind := {}                 # peer -> seconds that wait for them, or what a game would do to it
	var on_way := []                 # [when it is there, from, bytes], in order
	func open(f: Callable) -> String:
		if not works: return "There is no match."
		heard = f
		return ""
	func is_open() -> bool: return works and heard.is_valid()
	func close() -> void: heard = Callable()
	func peers() -> Dictionary:
		if not is_open(): return {}
		if me != 1: return {1: 0} if all[1].works else {}
		var out := {}
		for n in all:
			if n != 1 and all[n].works: out[n] = ids[n]
		return out
	func waits(peer: int) -> float: return behind.get(peer, -1.0)
	func send(peer: int, bytes: PackedByteArray, sure: bool) -> void:
		if not is_open() or not all.has(peer): return
		sent += bytes.size()
		if speed > 0.0:
			busy = maxf(busy, clock) + bytes.size() / speed
		if luck.randf() >= (drops if sure else loses):
			all[peer].on_way.append([maxf(busy, clock) + takes, me, bytes])
	func arrive() -> void:
		while not on_way.is_empty() and on_way[0][0] <= clock:
			var x: Array = on_way.pop_front()
			if is_open(): heard.call(x[1], x[2])
	## The connection is gone, with everything that was on it.
	func cut() -> void:
		works = false
		heard = Callable()
		on_way = []
		all[1].on_way = all[1].on_way.filter(func(x): return x[1] != me)

## The same over a real connection of the engine, inside this computer.
class Cable extends RefCounted:
	var peer := ENetMultiplayerPeer.new()
	var heard := Callable()
	var there := {}
	func is_open() -> bool: return heard.is_valid()
	func open(f: Callable) -> String:
		heard = f
		return ""
	func close() -> void: heard = Callable()
	func peers() -> Dictionary: return there
	func send(to: int, bytes: PackedByteArray, sure: bool) -> void:
		if not there.has(to): return
		peer.set_target_peer(to)
		peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if sure else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
		peer.put_packet(bytes)
	func poll() -> void:
		peer.poll()
		while peer.get_available_packet_count() > 0:
			var from := peer.get_packet_peer()
			var b := peer.get_packet()
			if heard.is_valid(): heard.call(from, b)

var catcher := Catcher.new()
var ran := 0
var bad := 0
var luck := RandomNumberGenerator.new()
var net := {}
var battle                           # way_battle.gd
var windows := []                    # way_window.gd
var people := {}                     # id -> what who_is says. 0 is our own window
var did := []                        # what the door was asked, [who, what, with]
var tickets := []
var things := {}                     # the board "eye"
var notes := []
var S := {}                          # name -> script


func _init() -> void:
	OS.add_logger(catcher)
	for n in ["line", "battle", "window", "switch"]:
		S[n] = load(HOME + "online/way_%s.gd" % n)
	var part := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (part.is_empty() or part[0] in m.name):
			_anew()
			call(m.name)
			battle.end()
			for w in windows: w.end()
	_check("no errors of the engine: %s" % [catcher.errors.slice(0, 4)], catcher.errors.is_empty())
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad else 0)


func _check(what: String, good: bool) -> void:
	ran += 1
	if not good:
		bad += 1
		print("FAILED  " + what)


func _anew() -> void:
	if battle != null: battle.end()
	for w in windows: w.end()
	luck.seed = 7
	Wire.clock = 0.0
	net = {}
	windows = []
	did = []
	tickets = []
	notes = []
	things = {"a": {"men": 8, "side": "blue"}, "b": {"men": 5, "side": "red"}}
	people = {0: {"seat": "lead", "side": "blue", "name": "Host", "leader": true}}
	battle = S.battle.new()
	battle.line_script = S.line
	battle.wire = _wire(1, 0)
	battle.who_is = func(id: int, own: bool) -> Dictionary: return people.get(0 if own else id, {})
	battle.log_line = notes.append
	battle.clock = func() -> float: return Wire.clock
	battle.door("eye", _eye)
	battle.put_board("eye", {"from": func(_who): return things, "may": func(who): return who.seat != "blind", "every": 0.25})
	battle.begin()


func _wire(number: int, id: int) -> Wire:
	var w := Wire.new()
	w.me = number; w.all = net; w.luck = luck
	net[number] = w
	if number != 1: net[1].ids[number] = id
	return w


# A window at a friend's.
func _far(number: int, id: int, seat := "god", side := "blue"):
	var w = S.window.new()
	w.line_script = S.line
	w.clock = func() -> float: return 1000.0 + Wire.clock      # another computer, another clock
	w.wire = _wire(number, id)
	w.log_line = notes.append
	people[id] = {"seat": seat, "side": side, "name": "Player %d" % id}
	windows.append(w)
	w.begin()
	return w


# The window beside the battle.
func _near():
	var w = S.window.new()
	w.line_script = S.line
	w.clock = battle.clock
	windows.append(w)
	w.begin(battle)
	return w


func _eye(who: Dictionary, what: String, with: Dictionary, ticket: Dictionary):
	did.append([who, what, with])
	match what:
		"eye.act":
			if with.get("take") is String:
				if not things.has(with.take): return S.battle.no("gone", "That unit isn't there any more.")
				things.erase(with.take)
			if with.get("name") is String:
				things[with.name] = {"men": with.get("men", 1), "side": who.side}
			return {"ok": true, "text": "Done"}
		"eye.later":
			tickets.append(ticket)
			return null
		"eye.end":
			battle.end()
			return {"ok": true}
		"eye.broken":
			return {"ok": true, "node": battle}
	return S.battle.no("no", "This doesn't work.")


func _go(seconds := 0.5) -> void:
	for i in roundi(seconds / STEP):
		Wire.clock += STEP
		for n in net: net[n].arrive()
		battle.tick(STEP)
		for w in windows: w.tick(STEP)


# What came back: [answer, ...]
func _ask(w, what: String, with := {}) -> Array:
	var got := []
	w.ask(what, with, func(a): got.append(a))
	return got


# --- The calls ---------------------------------------------------------------------------------------

func test_the_switch_is_off() -> void:
	_check("off for players", S.switch.ON == false)


func test_ask_and_answer() -> void:
	for far in [true, false]:
		_anew()
		var how := "far" if far else "near"
		var w = _far(501, 76) if far else _near()
		_go(1.5)
		_check(how + ": open", w.state().open and battle.windows().size() == 1)
		var got := _ask(w, "eye.act", {"name": "c", "men": 3})
		_check(how + ": no answer within ask", got.is_empty() and w.state().waiting == 1)
		_go()
		_check(how + ": one answer: %s" % [got], got.size() == 1 and got[0].ok and got[0].text == "Done" and w.state().waiting == 0)
		_check(how + ": numbers come as from a file", did[0][2].men is float and did[0][2].men == 3)
		var who: Dictionary = did[0][0]
		_check(how + ": who: %s" % [who], who == ({"who": 1, "seat": "god", "side": "blue", "name": "Player 76", "leader": false, "own": false} if far else {"who": 0, "seat": "lead", "side": "blue", "name": "Host", "leader": true, "own": true}))
		var no := _ask(w, "eye.what")
		var door := _ask(w, "mod.x")
		var broken := _ask(w, "eye.broken")
		var node := _ask(w, "eye.act", {"x": Vector2.ONE})
		_go()
		_check(how + ": a no", no.size() == 1 and no[0].code == "no")
		_check(how + ": no door", door.size() == 1 and door[0].code == "no_door")
		_check(how + ": an answer that can't be sent", broken == [{"ok": true}])
		_check(how + ": what isn't plain data stays here", node.size() == 1 and node[0].code == "wrong")


func test_later_answers() -> void:
	var w = _far(501, 76)
	_go(1.5)
	var late := _ask(w, "eye.later")
	var next := _ask(w, "eye.act", {"name": "c"})
	w.want("eye")
	_go()
	_check("the second one doesn't wait for the first", late.is_empty() and next.size() == 1)
	_check("the board knows which of them is in it", w.has_in("eye", 2) and not w.has_in("eye", 1))
	battle.answer(tickets[0], {"ok": true, "text": "at last"})
	battle.answer(tickets[0], {"ok": false})
	_go()
	_check("answered once: %s" % [late], late.size() == 1 and late[0].text == "at last" and w.has_in("eye", 1))


func test_a_door_that_never_answers() -> void:
	var w = _far(501, 76)
	_go(1.5)
	var got := _ask(w, "eye.later")
	_go(50.0)
	_check("a minute's time", got.is_empty())
	_go(15.0)
	_check("then the battle says so: %s" % [got], got.size() == 1 and got[0].code == "no")
	battle.answer(tickets[0], {"ok": true})
	_go()
	_check("and not twice", got.size() == 1)


func test_nothing_stays_behind() -> void:
	var refs := _come_and_go()
	net = {}; windows = []; tickets = []
	battle = null
	_check("all of it is gone: %s" % [refs.map(func(x): return x.get_ref() == null)], refs.all(func(x): return x.get_ref() == null))
	_anew()


# In a function of its own, because what it holds goes only when it is over.
func _come_and_go() -> Array:
	var w = _far(501, 76); var near = _near()
	_go(1.5)
	_ask(w, "eye.later"); _ask(near, "eye.later")
	_go()
	var refs := [weakref(battle), weakref(w), weakref(near), weakref(battle._lines[0].line), weakref(battle._lines[501].line), weakref(w._line)]
	battle.end(); w.end(); near.end()
	_go(0.1)
	return refs


func test_order() -> void:
	var a = _far(501, 76); var b = _far(502, 77, "god", "red")
	_go(1.5)
	for i in 15:
		a.ask("eye.x", {"i": i}); b.ask("eye.x", {"i": i})
	_go(1.0)
	for id in [1, 2]:
		_check("in order for %d" % id, did.filter(func(x): return x[0].who == id).map(func(x): return int(x[2].i)) == range(15))


func test_the_battle_ends() -> void:
	for far in [true, false]:
		_anew()
		var w = _far(501, 76) if far else _near()
		var why := []
		w.closed.connect(why.append)
		_go(1.5)
		var later := _ask(w, "eye.later"); var end := _ask(w, "eye.end"); var after := _ask(w, "eye.act")
		_go()
		_check("each hears it once: %s %s %s" % [later, end, after], [later, end, after].all(func(x): return x.size() == 1 and x[0].code == "over"))
		_check("closed: %s" % [why], why == ["The battle is over."])
		var none := _ask(w, "eye.act")
		_go(0.1)
		_check("nobody there", none.size() == 1 and none[0].code == "over")


func test_the_window_goes() -> void:
	var gone := []
	battle.went.connect(gone.append)
	for w in [_far(501, 76), _near()]:
		_go(1.5)
		var got := _ask(w, "eye.later")
		_go(0.2)
		w.end()
		_check("nothing within end", got.is_empty())
		_go(0.3)
		_check("answered", got.size() == 1 and got[0].code == "over")
	_check("the battle knows: %s" % [gone], gone == [1, 0] and battle.windows().is_empty())
	battle.answer(tickets[0], {"ok": true})


# --- Boards, news, hints -----------------------------------------------------------------------------

func test_boards() -> void:
	for far in [true, false]:
		_anew()
		var how := "far" if far else "near"
		var w = _far(501, 76) if far else _near()
		var changed := []
		w.board_changed.connect(func(_b, keys): keys.sort(); changed.append(keys))
		_go(1.5)
		_check(how + ": nothing before somebody wants it", w.board("eye").is_empty() and not w.has_board("eye"))
		w.want("eye")
		_go()
		_check(how + ": all of it", w.board("eye") == {"a": {"men": 8.0, "side": "blue"}, "b": {"men": 5.0, "side": "red"}} and changed == [["a", "b"]])
		var before: int = net[1].sent
		_go(2.0)
		_check(how + ": nothing new, nothing sent (%d bytes)" % (net[1].sent - before), changed.size() == 1 and net[1].sent - before < 200)
		things.a.men = 7
		things.b.erase("side")
		things["c"] = {"men": 1}
		_go()
		_check(how + ": what changed: %s" % [changed], changed[-1] == ["a", "b", "c"] and w.board("eye") == {"a": {"men": 7.0, "side": "blue"}, "b": {"men": 5.0}, "c": {"men": 1.0}})
		things.erase("b")
		things.c = [1, 2]
		_go()
		things.c = {"men": 2}
		_go()
		_check(how + ": gone, and another kind", w.board("eye") == {"a": {"men": 7.0, "side": "blue"}, "c": {"men": 2.0}})
		var n: int = w.ask("eye.act", {"name": "d"})
		_check(how + ": not in yet", not w.has_in("eye", n))
		_go()
		_check(how + ": in", w.has_in("eye", n) and w.board("eye").has("d"))
		people[76 if far else 0].seat = "blind"
		_go()
		_check(how + ": may not any more", w.board("eye").is_empty() and not w.may_see("eye"))
		people[76 if far else 0].seat = "god"
		_go()
		_check(how + ": and again", w.board("eye").size() == things.size() and w.may_see("eye"))
		w.want("eye", false)
		things.a.men = 1
		_go()
		_check(how + ": not wanted", w.board("eye").is_empty())


func test_a_large_board_in_parts() -> void:
	var w = _far(501, 76)
	for i in 400: things["g%d" % i] = {"men": 8, "title": "Rifle squad %d" % i, "why": "x".repeat(40)}
	net[1].speed = 8.0 * 1024
	_go(1.5)
	w.want("eye")
	w.care("eye", ["g390", "g391"])
	var early := false
	var from := Wire.clock
	while not w.has_board("eye") and Wire.clock < from + 60.0:
		early = early or w.board("eye").has("g390") and not w.board("eye").has("g300")
		_go(STEP)
	_check("what somebody cares for comes first", early)
	_check("whole only at the end: %d" % w.board("eye").size(), w.board("eye").size() == things.size())
	# All of them change all the time. Those cared for are newer, but the others get their turn, too.
	var n: int = w.ask("eye.act", {"name": "new"})
	var seen := {}
	var gap := {"g390": 0.0, "g100": 0.0}
	var since := {"g390": Wire.clock, "g100": Wire.clock}
	var was := {}
	from = Wire.clock
	var in_after := -1.0
	while Wire.clock < from + 60.0:
		for key in things: things[key].men = luck.randi_range(1, 9999)
		_go(STEP)
		for key in w.board("eye"):
			if key in gap and w.board("eye")[key].men != was.get(key):
				gap[key] = maxf(gap[key], Wire.clock - since[key])
				since[key] = Wire.clock
				was[key] = w.board("eye")[key].men
			seen[key] = true
		if in_after < 0.0 and w.has_in("eye", n): in_after = Wire.clock - from
	print("  400 entries that all change, at 8 KB a second: cared for every %.1f s at most, the others every %.1f s; a request is in after %.1f s" % [gap.g390, gap.g100, in_after])
	_check("cared for more often", gap.g390 < gap.g100 and gap.g390 < 4.0)
	_check("the others get their turn, and the request is in", gap.g100 < 30.0 and in_after > 0.0 and w.board("eye").has("new"))
	_go(20.0)
	_check("right in the end", w.board("eye") == S.line.unpack(S.line.pack({"m": "x", "t": things})).t)


func test_busy_is_tried_once_more() -> void:
	for far in [true, false]:
		_anew()
		var how := "far" if far else "near"
		var w = _far(501, 76) if far else _near()
		w.want("eye")
		_go(1.5)
		var busy := [2]
		var order := []
		battle.door("eye", func(_who, what, with, _ticket):
			if busy[0] > 0 and what != "eye.free":
				busy[0] -= 1
				return S.battle.no("busy", "Too much.")
			order.append(int(with.get("i", 0)))
			return {"ok": true})
		var got := []
		for i in 2: w.ask("eye.x", {"i": i}, func(a): got.append([i, a.ok]))
		_go(0.4)
		var n: int = w.ask("eye.x", {"i": 2}, func(a): got.append([2, a.ok]))
		_check(how + ": nobody hears of it yet", got.is_empty() and not w.has_in("eye", 1) and not w.has_in("eye", n))
		_go(1.5)
		_check(how + ": all done, in order: %s %s" % [got, order], order == [0, 1, 2] and got == [[0, true], [1, true], [2, true]])
		_check(how + ": and on the board", range(1, 4).all(func(x): return w.has_in("eye", x)))
		busy[0] = 9
		var twice := _ask(w, "eye.x")
		_go(2.5)
		_check(how + ": busy again: %s" % [twice], twice.size() == 1 and twice[0].code == "busy" and busy[0] == 7)
		busy[0] = 1
		order.clear()
		var old := _ask(w, "eye.x", {"i": 5}); var newer := _ask(w, "eye.free", {"i": 6})
		_go(2.0)
		_check(how + ": never after a newer one: %s" % [order], order == [6] and old.size() == 1 and old[0].code == "busy" and newer[0].ok)


func test_busy_when_the_line_breaks() -> void:
	var w = _far(501, 76)
	_go(1.5)
	var busy := [1]
	battle.door("eye", func(_who, _what, with, _ticket):
		busy[0] -= 1
		if busy[0] >= 0: return S.battle.no("busy", "Too much.")
		did.append(int(with.i))
		return {"ok": true})
	var got := []
	for i in 2:
		w.ask("eye.x", {"i": i}, func(a): got.append(a.ok))
		_go(0.4)
	net[501].cut()
	_go(1.0)
	net[501].works = true
	_go(2.0)
	_check("both done once, in order: %s %s" % [did, got], did == [0, 1] and got == [true, true])


func test_news_and_hints() -> void:
	var a = _far(501, 76); var b = _far(502, 77, "medic", "red"); var c = _near()
	var got := {}
	for x in [["a", a], ["b", b], ["c", c]]:
		got[x[0]] = []
		x[1].news.connect(func(what, with): got[x[0]].append([what, with]))
		x[1].hinted.connect(func(what, with): got[x[0]].append(["hint", what, with]))
	_go(1.5)
	battle.tell("everyone", "eye.x", {"n": 1})
	battle.tell({"seat": "medic"}, "eye.seat"); battle.tell({"side": "blue"}, "eye.side"); battle.tell({"seat": "medic", "side": "blue"}, "eye.nobody"); battle.tell({}, "eye.nobody"); battle.tell("medic", "eye.nobody"); battle.tell(0, "eye.own"); battle.tell(2, "eye.two"); battle.tell("", "eye.nobody")
	_go()
	_check("to whom: %s" % got, got.a.map(func(x): return x[0]) == ["eye.x", "eye.side"] and got.b.map(func(x): return x[0]) == ["eye.x", "eye.seat", "eye.two"] and got.c.map(func(x): return x[0]) == ["eye.x", "eye.side", "eye.own"])
	var ears := []
	battle.ear("eye", func(who, what, with): ears.append([who.who, what, with]))
	a.hint("eye.pointer", {"at": [1, 2]}); c.hint("eye.pointer", {"at": [3, 4]})
	battle.hint("everyone", "eye.pointer", {"by": 1})
	a.hint("eye.pointer", {"at": "x".repeat(2000)})
	_go()
	ears.sort()
	_check("hints: %s" % [ears], ears == [[0, "eye.pointer", {"at": [3.0, 4.0]}], [1, "eye.pointer", {"at": [1.0, 2.0]}]] and got.b[-1] == ["hint", "eye.pointer", {"by": 1.0}])


func test_words_of_all_kinds() -> void:
	var w = _far(501, 76)
	_go(1.5)
	var text := "Größe \"x\" \\ \\u0041 \n Привет 日本 🎖 [[[{{{"
	w.ask("eye.x", {"t": text})
	_go()
	_check("letters stay: %s" % [did], did.size() == 1 and did[0][2].t == text)
	for t in [text, "plain", "\\\\u0000", "é".repeat(9000)]:
		_check("packed and unpacked", S.line.unpack(S.line.pack({"m": "x", "t": t})).get("t") == t)


# --- Bad lines ----------------------------------------------------------------------------------------

func test_the_line_breaks() -> void:
	var w = _far(501, 76)
	w.want("eye")
	_go(1.5)
	# It is done, but the answer gets lost.
	var got := _ask(w, "eye.act", {"name": "c"})
	w.tick(STEP)
	Wire.clock += 0.1
	net[1].arrive()
	battle.tick(STEP)
	_check("done", did.size() == 1)
	net[501].cut()
	var unsent := _ask(w, "eye.act", {"name": "d"})
	_go(1.0)
	_check("nothing yet, and the board stays", got.is_empty() and w.board("eye").size() == 2 and not w.state().open and battle.windows().is_empty())
	net[501].works = true
	_go(1.5)
	_check("the answer comes, and it wasn't done twice: %s" % [got], got.size() == 1 and got[0].ok and did.size() == 2 and unsent.size() == 1 and unsent[0].ok)
	_check("the board is whole", w.board("eye").size() == 4 and did[1][0].who == 1)


func test_a_board_after_a_break() -> void:
	for i in 200: things["g%d" % i] = {"men": 8, "why": "x".repeat(80)}
	var w = _far(501, 76)
	w.want("eye")
	_go(3.0)
	var changed := []
	var least := [999]
	w.board_changed.connect(func(_b, keys): keys.sort(); changed.append(keys))
	net[501].cut()
	_go(0.5)
	things.erase("g7"); things.g8.men = 1; things["new"] = {"men": 2}; things.g9 = [1]; things.g10 = "x"
	net[501].works = true
	net[1].speed = 8.0 * 1024
	for i in 200:
		_go(STEP)
		least[0] = mini(least[0], w.board("eye").size())
	_check("never empty or half, %d at least" % least[0], least[0] >= 202)
	_check("told once what is different: %s" % [changed], changed == [["g10", "g7", "g8", "g9", "new"]])
	_check("and it is right", w.has_board("eye") and w.board("eye") == S.line.unpack(S.line.pack({"m": "x", "t": things})).t)


func test_leaving_and_dropping_out() -> void:
	var said := []
	battle.left.connect(func(who): said.append("left %d" % who))
	battle.went.connect(func(who): said.append("went %d" % who))
	var a = _far(501, 76); var b = _far(502, 77); var c = _near()
	_go(1.5)
	net[501].cut()
	_go(0.3)
	b.end()
	_go(0.3)
	c.end()
	_go(0.3)
	_check("who left and who dropped out: %s" % [said], said == ["went 1", "left 2", "went 2", "left 0", "went 0"])
	a.end()
	# The last word and the end of the connection can come in the same frame. A last word of an older line doesn't count.
	for old in [false, true]:
		said.clear()
		var d = _far(503, 78)
		_go(1.5)
		if old:
			battle._came(503, S.line.head(S.line.BYE, d._line.number + 1, S.line.HEAD))
		else:
			d.end()
			Wire.clock += 0.1
			net[1].arrive()
		net[503].works = false
		battle.tick(STEP)
		_check("in the same frame: %s" % [said], said == (["went 3"] if old else ["left 3", "went 3"]))


func test_old_requests_arent_done_late() -> void:
	var w = _far(501, 76)
	_go(1.5)
	var done := _ask(w, "eye.act", {"name": "c"})
	w.tick(STEP)
	Wire.clock += 0.1
	net[1].arrive(); battle.tick(STEP)
	net[501].on_way = []
	var never := _ask(w, "eye.act", {"name": "never"})
	net[501].cut()
	w.tick(STEP)
	var unsent := _ask(w, "eye.act", {"name": "unsent"})
	_go(10.0)
	_check("not sent, so it is sure: %s" % [unsent], unsent.size() == 1 and unsent[0].code == "lost" and done.is_empty() and never.is_empty())
	net[501].works = true
	_go(1.5)
	_check("done is done: %s" % [done], done.size() == 1 and done[0].ok)
	_check("too late: %s" % [never], never.size() == 1 and never[0].code == "lost" and not things.has("never") and not things.has("unsent"))
	var again := _ask(w, "eye.act", {"name": "e"})
	_go()
	_check("it goes on", again.size() == 1 and again[0].ok)


func test_a_line_that_stands_still() -> void:
	# It never breaks, so the window can't know. What was held up for long isn't done, and what comes afterwards is.
	var w = _far(501, 76)
	_go(1.5)
	for held in [3.0, 8.0]:
		var got := _ask(w, "eye.act", {"name": "held %d" % held})
		w.tick(STEP)
		for x in net[1].on_way: x[0] += held
		_go(held - 1.0)
		_check("still on its way", got.is_empty())
		_go(3.0)
		_check("%d s: %s" % [held, got], got.size() == 1 and got[0].ok == (held < 5.0) and things.has("held %d" % held) == (held < 5.0) and (held < 5.0 or got[0].code == "lost"))
	var next := _ask(w, "eye.act", {"name": "next"})
	_go()
	_check("and it goes on", next.size() == 1 and next[0].ok and things.has("next"))


func test_never_back() -> void:
	var w = _far(501, 76)
	_go(1.5)
	var got := _ask(w, "eye.later")
	_go(0.2)
	net[501].cut()
	_go(35.0)
	_check("nobody waits for ever: %s" % [got], got.size() == 1 and got[0].code == "lost")


func test_back_with_a_new_game() -> void:
	var a = _far(501, 76); var b = _far(502, 77)
	_go(1.5)
	net[501].cut(); a.end(); windows.erase(a)
	_go(1.0)
	var again = _far(503, 76)
	_go(1.5)
	_check("the same number: %s" % battle.windows(), battle.windows().keys() == [2, 1] and again.state().open)
	again.ask("eye.x")
	_go()
	_check("and its first request counts", did.size() == 1 and did[0][0].who == 1)


func test_something_sure_vanishes() -> void:
	var w = _far(501, 76)
	w.want("eye")
	_go(1.5)
	net[1].drops = 1.0
	things["c"] = {"men": 1}
	_go(0.3)
	net[1].drops = 0.0
	things["d"] = {"men": 1}
	_go(3.0)
	_check("both begin anew: %s" % [w.board("eye")], w.board("eye").size() == 4 and w.state().open)
	net[501].drops = 1.0
	var got := _ask(w, "eye.act", {"name": "e"})
	_go(0.2)
	net[501].drops = 0.0
	_go(30.0)
	_check("a request that vanished without a trace has an answer, too: %s" % [got], got.size() == 1)


func test_another_battle() -> void:
	var w = _far(501, 76)
	_go(1.5)
	var got := _ask(w, "eye.later")
	_go(0.2)
	net[501].cut()                       # it doesn't hear the end of the first one
	_go(0.2)
	battle.end(); battle.begin()
	net[501].works = true
	_go(1.5)
	_check("for the old one: %s" % [got], got.size() == 1 and got[0].code == "over" and w.state().open)
	battle.answer(tickets[0], {"ok": true})
	_go()
	_check("no second answer", got.size() == 1)


func test_a_slow_line() -> void:
	var w = _far(501, 76)
	for i in 300: things["g%d" % i] = {"men": 8, "side": "blue", "title": "Rifle squad %d" % i, "owner": "ai", "order": "hold"}
	net[1].speed = 8.0 * 1024
	net[1].takes = 0.15
	_go(1.5)
	w.want("eye")
	_go(1.0)
	var times := []
	for i in 30:
		for g in things.values(): g.men = float(luck.randi_range(1, 8)) if g.has("title") else g.men
		var from := Wire.clock
		var got := _ask(w, "eye.x")
		while got.is_empty() and Wire.clock < from + 20.0: _go(STEP)
		times.append(Wire.clock - from)
		_go(1.0)
	times.sort()
	print("  8 KB a second: answers after %.2f s in the middle, %.2f s at most; delay %.2f" % [times[15], times[-1], w.state().delay])
	_check("answers don't stand behind boards: %s" % times[-1], times[-1] < 4.0 and times[15] < 2.0)
	_go(12.0)
	_check("the newest state is there", w.board("eye") == S.line.unpack(S.line.pack({"m": "x", "t": things})).t)


func test_one_limit_for_all() -> void:
	# Mods and news need more than there is. Boards still get a little, and all of ours stays below the limit.
	var w = _far(501, 76)
	for i in 300: things["g%d" % i] = {"men": 8, "why": "x".repeat(100)}
	w.want("eye")
	_go(1.5)
	var kb := {}
	for mods in [0, 26, 60]:
		var at: int = net[1].sent
		for i in 600:
			for t in things.values(): t.men = luck.randi_range(1, 9999); t.why = "%d" % luck.randi() + "x".repeat(100)
			battle.spent(501, int(mods * 1024 * STEP))
			if i == 200: at = net[1].sent       # what was at hand is used up
			_go(STEP)
		kb[mods] = (net[1].sent - at) / 1024.0 / (400 * STEP)
	print("  the way sends %.1f KB a second, %.1f beside 26 KB of mods, %.1f beside 60 KB" % [kb[0], kb[26], kb[60]])
	_check("32 in all: %s" % kb, kb[0] > 22 and kb[0] < 34 and kb[26] > 4 and kb[26] < 8 and kb[60] > 3 and kb[60] < 5)
	var from := Wire.clock
	var got := _ask(w, "eye.x")
	while got.is_empty() and Wire.clock < from + 20.0: _go(STEP)
	print("  an answer after %.2f s then" % (Wire.clock - from))
	_check("an answer comes all the same", got.size() == 1 and Wire.clock - from < 0.5)


func test_a_real_connection() -> void:
	var here := Cable.new(); var there := Cable.new()
	var port := 0
	for i in 20:
		var one := 20000 + randi() % 30000
		if here.peer.create_server(one, 4) == OK:
			port = one
			break
	if port == 0 or there.peer.create_client("127.0.0.1", port) != OK:
		print("  no connection can be opened here, so this part was left out")
		return
	here.peer.peer_connected.connect(func(n): here.there[n] = 76)
	there.peer.peer_connected.connect(func(n): there.there[n] = 0)
	battle.end()
	battle.wire = here
	battle.begin()
	var w = _far(501, 76)
	w.wire = there
	w.want("eye")
	for i in 600: things["g%d" % i] = {"men": 8, "title": "Größe %d" % i}
	var go := func(until: Callable) -> bool:
		for i in 1000:
			here.poll(); there.poll()
			battle.tick(0.01); w.tick(0.01)
			if until.call(): return true
			OS.delay_msec(2)
		return false
	_check("the board comes over", go.call(func(): return w.board("eye").size() == things.size()))
	var got := []
	for i in 30: w.ask("eye.act", {"name": "n%d" % i}, func(a): got.append(a.ok))
	_check("so do the answers", go.call(func(): return got.size() == 30) and not false in got)
	_check("all is on the board", go.call(func(): return w.has_in("eye", 30)) and w.board("eye").has("n29"))
	battle.end()
	_check("and the end", go.call(func(): return not w.state().open))
	there.peer.close(); here.peer.close()


func test_a_random_evening() -> void:
	# Windows come and go, lines are slow, lose and break. At the end each request has exactly one answer, was done at most once,
	# and every board is as things stand.
	var all := {}
	var twice := {}
	var tries := []
	battle.door("eye", func(who, _what, with, ticket):
		var key := "%d %d" % [who.who, with.i]
		twice[key] = twice.get(key, 0) + 1
		things["g%d" % (int(with.i) % 20)] = {"by": who.who, "i": with.i}
		if int(with.i) % 5 == 0 and luck.randf() < 0.5:
			twice[key] -= 1
			return S.battle.no("busy", "Too much.")
		if int(with.i) % 7 == 0:
			tries.append(ticket)
			return null
		return {"ok": true})
	var far := [_far(501, 76), _far(502, 77), _far(503, 78)]
	far.append(_near())
	for w in far: w.want("eye")
	far[0].care("eye", ["g3", "g4", "none"])
	for i in 3000:
		var w = far[luck.randi() % 4]
		if luck.randf() < 0.3:
			var key := "%d %d" % [far.find(w), i]
			all[key] = 0
			w.ask("eye.x", {"i": i}, func(_a): all[key] += 1)
		if luck.randf() < 0.01:
			var n: int = [501, 502, 503][luck.randi() % 3]
			if net[n].works: net[n].cut()
			else: net[n].works = true
		if luck.randf() < 0.02:
			net[501 + luck.randi() % 3].works = true
		if luck.randf() < 0.01:
			net[[1, 501, 502][luck.randi() % 3]].drops = [0.0, 0.0, 0.02][luck.randi() % 3]
		if luck.randf() < 0.01: net[1].speed = [0.0, 6000.0, 40000.0][luck.randi() % 3]
		if not tries.is_empty() and luck.randf() < 0.2:
			battle.answer(tries.pop_front(), {"ok": true})
		_go(STEP)
	for n in net:
		net[n].works = true; net[n].drops = 0.0; net[n].speed = 0.0
	_go(10.0)                            # some reach the door only now
	for t in tries: battle.answer(t, {"ok": true})
	_go(40.0)
	_check("each has one answer, of %d" % all.size(), all.values().all(func(n): return n == 1))
	_check("none was done twice, of %d" % twice.size(), twice.values().all(func(n): return n <= 1) and twice.size() > all.size() / 2)
	var right = S.line.unpack(S.line.pack({"m": "x", "t": things})).t
	_check("all boards are right", far.all(func(w): return w.board("eye") == right))
	_check("nobody was taken for a cheat: %s" % [notes], not notes.any(func(t): return "never sends" in t))


# --- Hostile windows ----------------------------------------------------------------------------------

func test_too_much() -> void:
	var w = _far(501, 76); var good = _far(502, 77)
	_go(1.5)
	var codes := {}
	for i in 200:
		w.ask("eye.x", {}, func(a): codes[a.get("code", "")] = codes.get(a.get("code", ""), 0) + 1)
	var got := _ask(good, "eye.act")
	_go(1.0)
	_check("some are done, the rest are busy, and the other window notices nothing: %s" % codes, codes.get("busy", 0) > 100 and codes.get("no", 0) >= 40 and got.size() == 1)


func test_hello_again_and_again() -> void:
	# Found by our own attacker: each new token once had all limits anew. With an id, and without one as in a match by address.
	for id in [76, 0]:
		_anew()
		people[-1] = {"seat": "god", "side": "blue", "name": "x"}
		battle.who_is = func(id_: int, own: bool) -> Dictionary: return people.get(0 if own else -1 if id_ == 0 else id_, {})
		_far(501, id).end()
		windows.clear()
		if id == 0: people[0] = {"seat": "lead", "side": "blue", "name": "Host", "leader": true}
		for i in 300: things["g%d" % i] = {"men": 8, "text": "x".repeat(300)}
		var wire = net[501]
		wire.open(func(_p, _b): pass)
		var came := [0]
		var count := func(_w): came[0] += 1
		battle.came.connect(count)
		var before: int = net[1].sent
		for i in 400:
			var line = S.line.new()
			line.number = 1000 + i
			line.send = func(b, sure): wire.send(1, b, sure)
			var hello: PackedByteArray = S.line.head(S.line.HELLO, line.number, S.line.HEAD + 9)
			hello[S.line.HEAD] = S.battle.SPEAKS
			hello.encode_u32(S.line.HEAD + 1, i)
			wire.send(1, hello, true)
			line.put(0, {"m": "want", "board": "eye", "on": true})
			for n in 40: line.put(0, {"m": "ask", "n": n + 1, "got": 0, "what": "eye.later", "with": {}})
			line.tick(0.01)
			_go(STEP)
		var kb: float = (net[1].sent - before) / 1024.0
		print("  400 hellos in 20 s: %d lines, %d records, %d requests, %.0f KB" % [came[0], battle._known.size(), did.size(), kb])
		_check("one line a second", came[0] <= 21 and battle._known.size() <= 4)
		_check("64 open requests for the player", did.size() <= 64 * 4)
		_check("not more bytes than for others", kb < 96 + 48 * 20)      # it was 346


# KB a second to everybody together, while a large board changes all the time.
func _kb(seconds: float) -> float:
	var at: int = net[1].sent
	for i in roundi(seconds / STEP):
		if i % 4 == 0:
			for t in things.values(): t.why = "%d" % luck.randi() + "x".repeat(100)
		_go(STEP)
	return (net[1].sent - at) / 1024.0 / seconds


func test_all_friends_together() -> void:
	for i in 300: things["g%d" % i] = {"men": 8, "why": ""}
	for i in 5:
		var w = _far(501 + i, 80 + i)
		w.want("eye")
	_kb(20.0)
	var kb := _kb(10.0)
	print("  five friends: %.1f KB a second together" % kb)
	_check("96 for five friends", kb > 70 and kb < 98)


func test_boards_make_way_for_the_match() -> void:
	var w = _far(501, 76)
	for i in 300: things["g%d" % i] = {"men": 8, "why": ""}
	w.want("eye")
	_kb(12.0)
	var free := _kb(5.0)
	net[1].behind[1] = 0.0               # somebody else's number
	net[1].behind[501] = 0.12
	_kb(2.0)
	var short := _kb(6.0)
	var got := _ask(w, "eye.act", {"name": "now"})
	_go(0.3)
	_check("answers go on", got.size() == 1 and got[0].ok)
	net[1].behind[501] = 0.0
	var soon := _kb(2.0)
	var later := []
	for i in 6: later.append(snappedf(_kb(2.0), 0.1))
	_check("a field that was set as `t.why` arrives", w.board("eye").a.why != "")
	var kb_ := 0.0
	print("  boards: %.1f KB a second, %.1f while the match is short of line, then %.1f, %s" % [free, short, soon, later])
	_check("they make way", free > 22 and short > 2.5 and short < 5.5)
	_check("and come back slowly, not at once", soon < 12 and later[0] < 20 and later[5] > 22)
	# It is empty in between, so the match gets all it wants
	for i in 400:
		net[1].behind[501] = 0.05 if i % 3 else 0.0
		_go(STEP)
	_check("a queue that empties in between is none", not battle._lines[501].line.makes_way())
	net[1].behind[501] = 0.2
	_go(1.0)
	_check("and makes way again", battle._lines[501].line.makes_way())
	# A screen that has just been opened doesn't wait. Whoever opens it again and again doesn't get more by that.
	for t in things.values(): t.why = "x"
	_go(12.0)
	w.want("eye", false); _go(0.5)
	w.want("eye")
	var from := Wire.clock
	while not w.has_board("eye") and Wire.clock < from + 20.0: _go(STEP)
	_check("a new board comes at once: %.2f s" % (Wire.clock - from), Wire.clock - from < 1.5 and battle._lines[501].line.makes_way())
	var at: int = net[1].sent
	for i in 60:
		w.want("eye", false); _go(0.25)
		w.want("eye"); _go(0.25)
	kb_ = (net[1].sent - at) / 1024.0
	print("  a board opened in %.2f s; opened 60 times in 30 s: %.0f KB" % [Wire.clock - from - 30.0, kb_])
	_check("not again and again", kb_ < 48 + 30 * 6)
	# Whoever comes back over a new line doesn't get more by that
	net[501].cut(); _go(0.3)
	net[501].works = true
	_go(2.5)
	_check("also with a new line", battle._lines.has(501) and battle._lines[501].line.makes_way())
	net[1].behind.erase(501)
	_kb(12.0)
	_check("nobody can tell: as before", not battle._lines[501].line.makes_way())


class Count extends RefCounted:
	static var on = true
	static var rate = 200000
	static var _book = {}


class Field extends RefCounted:
	var there := true
	func missing(_a, _b, _c) -> Array: return [] if there else ["x"]
	func script(_path: String): return Count


func test_what_the_game_counts() -> void:
	var s: GDScript = load(HOME + "game/wire.gd")
	var made := GDScript.new()
	made.source_code = s.source_code + "\nvar open_ := true\n"
	made.source_code = made.source_code.replace("func is_open() -> bool:\n", "func is_open() -> bool:\n\tif open_: return true\n")
	made.reload()
	var w = made.new()
	w.field = Field.new()
	var now := Time.get_ticks_msec()
	Count._book = {5: [100000, now, 0, false], 6: [100000, now - 400, 0, false], 7: [1000, now - 9000, 0], 8: "x", 9: [], 10: ["a", {}], 11: [1, null]}
	var all := range(4, 12).map(func(n): return w.waits(n))
	_check("half a second, less with the time, never below nothing: %s" % [all], all[1] > 0.3 and all[1] <= 0.5 and all[2] <= 0.1 and all[2] >= 0.0 and all[3] == 0.0)
	_check("and whatever isn't as expected can't be told", [all[0], all[4], all[5], all[6], all[7]].all(func(x): return x < 0.0))
	for bad_ in [["on", false], ["on", null], ["on", "x"], ["rate", 0], ["rate", "x"], ["_book", 5]]:
		var was = Count[bad_[0]]
		Count[bad_[0]] = bad_[1]
		_check("%s" % [bad_], w.waits(5) < 0.0)
		Count[bad_[0]] = was
	var older = made.new()
	older.field = Field.new()
	older.field.there = false
	_check("an older game", older.waits(5) < 0.0)


func test_a_number_and_its_person() -> void:
	var a = _far(501, 76)
	people[77] = {"seat": "god", "side": "red", "name": "y"}
	_go(1.5)
	_check("there and back", battle.person(1) == 76 and battle.number_of(76) == 1)
	_check("somebody whose window isn't there yet has a number already", battle.number_of(77) == 2 and battle.person(2) == 0)
	_far(502, 77)
	_go(1.5)
	_check("and keeps it", battle.windows().has(2) and battle.person(2) == 77)
	net[501].cut(); a.end()
	_go(0.5)
	_check("gone", battle.person(1) == 0 and battle.number_of(76) == 1)
	_check("nobody", battle.person(0) == 0 and battle.person(9) == 0 and battle.number_of(0) == -1 and battle.number_of(5) == -1)


func test_people_take_turns() -> void:
	# One asks for forty things that take 5 ms each, another for one thing a moment later.
	var a = _far(501, 76); var b = _far(502, 77)
	_go(1.5)
	battle.door("eye", func(who, _what, _with, _ticket):
		did.append(who.who)
		OS.delay_msec(5)
		return {"ok": true})
	for i in 40: a.ask("eye.x")
	_go(0.2)
	var before := did.size()
	b.ask("eye.x")
	_go(0.25)
	_check("a few in each frame (%d), and the other one doesn't wait for all: %s" % [before, did.find(2) - before], before in range(1, 14) and did.find(2) >= before and did.find(2) - before <= 6)
	_go(3.0)
	_check("all are done", did.size() == 41)


# The window beside a battle in a second program. All connections there come without a Steam number, id 0.
func _second_program(friends := false):
	var w = _far(501, 0)
	windows.clear()
	battle.end()
	people = {}
	if friends: people[77] = {"seat": "god", "side": "red", "name": "Friend"}
	battle.beside = {"seal": w.seal(), "who": func(): return {"seat": "lead", "side": "blue", "name": "", "leader": true}}
	battle.begin()
	windows.append(w)
	return w


# Somebody who builds the first word themselves.
func _knock(peer: int, token: String, secret: PackedByteArray) -> void:
	var hello: PackedByteArray = S.line.head(S.line.HELLO, 4000 + peer, S.line.HEAD + 1)
	hello[S.line.HEAD] = S.battle.SPEAKS
	net[peer].send(1, hello + token.hex_decode() + secret, true)


func test_only_the_window_beside() -> void:
	var w = _second_program()
	var seal: String = battle.beside.seal
	var secret: PackedByteArray = w._secret
	_check("the seal is no secret: %s" % seal, seal.length() == 64 and not secret.hex_encode() in seal and not seal in secret.hex_encode())
	# Strangers are there first.
	var plain = _far(502, 0)
	people.clear()
	_wire(503, 0).open(func(_p, _b): pass)
	w.end(); w.begin()                   # this one has the secret, but wasn't told to show it
	for i in 40:
		_knock(503, "0011223344556677", [S.line.new_secret(), seal.hex_decode(), PackedByteArray(), secret.slice(1), secret + secret][i % 5])
		_go(0.1)
	_check("strangers get nowhere: %s" % [notes], battle.windows().is_empty() and battle._known.is_empty() and notes.filter(func(t): return "knocked" in t).size() == 1)
	w.begin(null, true)
	_go(1.5)
	var me: Dictionary = battle.windows().values()[0] if battle.windows().size() == 1 else {}
	_check("the player's own window gets in and leads: %s" % [me], me.get("leader") == true and me.get("seat") == "lead" and me.get("own") == false and me.who == 1)
	_check("and can do something", _ask(w, "eye.act", {"name": "z"}).is_empty())
	_go(0.5)
	_check("done", did.size() == 1 and did[0][0].leader)
	var got := _ask(plain, "eye.act", {"name": "stranger"})
	_go(6.0)
	_check("a stranger's request is never done: %s" % [got], did.size() == 1 and got.size() == 1 and got[0].code == "lost")
	# Even with the secret: another one while it is there, and after it broke off.
	for token in ["0011223344556677", w._token.hex_encode()]:
		_knock(503, token, secret)
		_go(1.5)
		_check("a second window is refused", battle._lines.keys() == [501])
	net[501].cut()
	_go(0.5)
	_knock(503, "0011223344556677", secret)
	_go(1.5)
	_check("also after the first has gone", battle._lines.is_empty())
	# The same window comes back, over a new connection.
	net.erase(501)
	w.wire = _wire(504, 0)
	var after := _ask(w, "eye.act", {"name": "back"})
	_go(2.0)
	_check("the same window comes back as the same: %s" % [after], battle._lines.keys() == [504] and battle.windows().has(1) and after.size() == 1 and after[0].ok and did.size() == 2)
	# The next battle has another secret.
	battle.end(); w.end()
	battle.beside = {"seal": w.seal(), "who": battle.beside.who}
	battle.begin()
	_knock(503, "0011223344556677", secret)
	_go(1.5)
	_check("an old secret is worth nothing", battle._lines.is_empty() and w._secret != secret)
	w.begin(null, true)
	_go(1.5)
	_check("the new one is", battle.windows().size() == 1)
	for none in [{}, {"seal": "", "who": battle.beside.who}, {"seal": null, "who": battle.beside.who}]:
		battle.end()
		battle.beside = none
		battle.begin()
		w.end(); w.begin(null, true)
		_knock(503, "0011223344556677", PackedByteArray())
		_go(1.5)
		_check("without a seal nobody is it", battle._lines.is_empty())


func test_friends_beside_a_second_program() -> void:
	var w = _second_program(true)
	w.begin(null, true)
	var friend = _far(502, 77)
	_go(2.0)
	var all: Dictionary = battle.windows()
	_check("a friend comes in as always, and only the own window leads: %s" % [all], all.size() == 2 and all.values().filter(func(x): return x.leader).size() == 1 and all.values().any(func(x): return x.name == "Player 77" and not x.leader))
	friend.end()
	friend.wire = _wire(505, 77)
	friend._secret = S.line.new_secret()
	friend.begin(null, true)
	_go(2.0)
	_check("a friend who claims to be it doesn't get in by that", battle.windows().size() == 1)
	var b: Array = _ask(w, "eye.act", {"name": "q"})
	_go(0.5)
	_check("the own window notices nothing", b.size() == 1 and b[0].ok)


func test_a_friend_shows_who_they_are() -> void:
	# In one program nobody is asked.
	var marks := {}
	var w = _far(501, 76)
	w.show_seal = func(seal: String): marks[76] = seal
	_go(1.5)
	_check("in one program nothing changes", marks.is_empty() and battle.windows().has(1) and not w._beside)
	# In a second one the list comes from the host's window, and each friend has a seal in it. Here it takes two seconds.
	_anew()
	people[76] = {"seat": "god", "side": "red", "name": "Friend", "seal": ""}
	var they = people[76]
	var false_one = _far(503, 76); people[76] = they      # says that it is the friend, before they are there
	var calls := [0]
	false_one.show_seal = func(_seal): calls[0] += 1       # it has no way to set the friend's mark
	false_one.want("eye")
	var got := _ask(false_one, "eye.act", {"name": "x"})
	_go(8.0)
	_check("whoever only says so is asked, and nothing else: %s" % [got], battle.windows().is_empty() and battle._known.is_empty() and calls[0] > 2 and not false_one.has_board("eye") and got.size() == 1 and got[0].code == "lost" and did.is_empty())
	w = _far(501, 76); people[76] = they
	w.show_seal = func(seal: String): marks[76] = seal
	var mine := _ask(w, "eye.act", {"name": "y"})
	_go(2.0)
	_check("the friend waits for the list", marks.has(76) and battle.windows().is_empty())
	they.seal = marks[76]
	_go(2.0)
	_check("then they are in, alone: %s" % [mine], battle._lines.keys() == [501] and battle.windows().size() == 1 and mine.size() == 1 and mine[0].ok and did.size() == 1)
	_check("the seal is no secret", not w._secret.hex_encode() in str(marks) and marks[76].length() == 64)
	# With the seal, which everybody in the lobby can read, and with secrets of their own.
	for secret in [marks[76].hex_decode(), S.line.new_secret(), PackedByteArray(), w._secret.slice(1)]:
		_knock(503, "0011223344556677", secret)
		_go(1.5)
	_check("knowing the seal is no help", battle._lines.keys() == [501])
	var before := did.size()
	net[501].cut()
	_go(1.0)
	net.erase(501)
	w.wire = _wire(504, 76)
	mine = _ask(w, "eye.act", {"name": "z"})
	_go(3.0)
	_check("the friend comes back by themselves: %s" % [mine], battle._lines.keys() == [504] and battle.windows().has(1) and mine[0].ok and did.size() == before + 1)
	# The next battle, and the mark of the last one is still there.
	var old: String = marks[76]
	battle.end(); battle.begin()
	w.end(); w.begin()
	_go(3.0)
	_check("another secret for another battle", marks[76] != old and battle.windows().is_empty())
	they.seal = marks[76]
	_go(2.0)
	_check("and in", battle.windows().size() == 1)
	# Taken off the list: out, like everybody.
	people.erase(76)
	_go(0.5)
	_check("out", battle._lines.is_empty())
	# A window that can't set a mark isn't let in, and nothing waits for ever.
	_anew()
	w = _far(501, 76)
	people[76]["seal"] = ""
	mine = _ask(w, "eye.act")
	_go(8.0)
	_check("without a mark there is no line, and requests end: %s" % [mine], mine.size() == 1 and mine[0].code == "lost" and battle._lines.is_empty())
	_check("it takes a while, so no note yet", notes.is_empty())
	_go(30.0)
	_check("then both ends say so, once: %s" % [notes], notes.size() == 2 and notes.any(func(t): return "can't show" in t) and notes.any(func(t): return "still doesn't know" in t))
	w.show_seal = func(seal: String): people[76].seal = seal
	_go(3.0)
	_check("and it still works later", battle.windows().size() == 1)
	# Out and in again: a new window, or the same one, with another secret.
	var first: String = people[76].seal
	w.end(); _go(1.0)
	_check("out by themselves", battle.windows().is_empty())
	w.begin(); _go(4.0)
	_check("in again with a new secret", battle.windows().has(1) and people[76].seal != first)
	net[501].cut(); net.erase(501); _go(1.0)
	var they_: Dictionary = people[76]
	w = _far(505, 76); people[76] = they_
	first = they_.seal
	w.show_seal = func(seal: String): they_.seal = seal
	_go(4.0)
	_check("the game was started anew: in with a new secret and the old number", battle.windows().has(1) and they_.seal != first)


func test_friend_and_own_window_in_a_second_program() -> void:
	var w = _second_program(true)
	people[77]["seal"] = ""
	w.begin(null, true)
	var friend = _far(502, 77)
	people[77] = {"seat": "god", "side": "red", "name": "Friend", "seal": ""}
	friend.show_seal = func(seal: String): people[77].seal = seal
	_go(4.0)
	var all: Dictionary = battle.windows()
	_check("both are in, one leads: %s" % [all], all.size() == 2 and all.values().filter(func(x): return x.leader).size() == 1)
	_knock(502, friend._token.hex_encode(), w._secret)      # the friend's connection with the host's secret: still only the friend, and not proven
	_go(1.0)
	_check("the leader stays one", battle.windows().values().filter(func(x): return x.leader).size() == 1)
	_check("nobody was taken for a stranger: %s" % [notes], not notes.any(func(t): return "refused" in t or "knocked" in t))


func test_out_of_the_list_for_a_moment() -> void:
	# The list of people came late once, and an idle friend's window then waited for ever.
	var w = _far(501, 76)
	w.want("eye")
	_go(1.5)
	var they = people[76]
	people.erase(76)
	_go(0.5)
	_check("out", battle._lines.is_empty())
	people[76] = they
	_go(4.0)
	things["new"] = {"men": 3}
	_go(1.0)
	_check("in again by itself, with the number of before", battle.windows().has(1) and w.board("eye").has("new"))
	# The same for the window beside a second program.
	_anew()
	w = _second_program()
	var there := [true]
	battle.beside.who = func(): return {"seat": "lead", "side": "blue", "name": "", "leader": true} if there[0] else {}
	w.begin(null, true)
	_go(1.5)
	there[0] = false
	_go(0.5)
	_check("out", battle._lines.is_empty())
	there[0] = true
	_go(4.0)
	_check("and in", battle.windows().has(1))


func test_nonsense() -> void:
	var w = _far(501, 76); var good = _far(502, 77)
	_go(1.5)
	var L = S.line
	var number: int = w._line.number
	for i in 3000:
		var b := PackedByteArray()
		for j in luck.randi_range(0, 40): b.append(luck.randi() % 256)
		if b.size() >= 5 and luck.randf() < 0.7: b.encode_u32(1, number)
		if b.size() >= 5: b[0] = luck.randi() % 9
		battle._came(501, b)
		if i % 50 == 0: _go(STEP)
	_go(1.0)
	var got := _ask(good, "eye.act")
	_go()
	_check("the other one plays on", got.size() == 1 and got[0].ok)
	for text in ['{"m":"ask","n":1e99,"what":"eye.x","with":{}}', '{"m":"ask","n":-1}', '{"m":"ask","n":"1"}', '{"m":"ask","n":5,"what":5,"with":[]}', '{"m":"ask","n":6,"what":"eye.x"}', '{"m":"want","board":[],"on":true}', '{"m":"want","board":"eye","on":"x"}', '{"m":"want","board":"eye","on":{}}', '{"m":"here","at":"x"}', '{"m":"here"}', '{"m":"ask","n":8,"what":"eye.x","with":{},"at":[],"old":"x"}', '{"m":"care","board":[],"keys":5}', '{"m":"care","board":"eye","keys":[5,{}]}', '{"m":"hint","what":{},"with":3}', '{"m":7}', '[]', '{"m":"answer","n":1}', '{"m":"board","board":"eye","n":1}', '{"m":"ask","n":7,"what":"eye.x","with":{},"got":[]}']:
		_anew()
		_far(501, 76)
		_go(1.5)
		_raw(501, windows[0]._line.number, battle._lines[501].line._got[0] + 1, text)
		_go(0.3)
	_check("no harm", true)
	for text in ["{\"m\":\"" + "\\u0000\"}", "[".repeat(5000), "{\"m\":\"ä\"}", "x"]:
		_anew()
		var one = _far(501, 76)
		_go(1.5)
		_raw(501, one._line.number, battle._lines[501].line._got[0] + 1, text)
		_go(3.0)
		_check("isn't heard any more", not one.state().open and notes.any(func(t): return "never sends" in t))
		net[501].cut()
		_far(504, 76)
		_go(2.0)
		_check("also not with another line", battle.windows().is_empty())
	_check("not even large ones", L.MOST_DEEP < 64)


func _raw(peer: int, number: int, n: int, text: String) -> void:
	var bytes := text.to_utf8_buffer()
	var b: PackedByteArray = S.line.head(S.line.PIECE, number, S.line.PIECE_HEAD)
	b[5] = 128
	b.encode_u32(6, n)
	battle._came(peer, b + bytes.slice(0, 4096))


func test_a_hostile_battle() -> void:
	# A window gets anything at all from the battle.
	var w = _far(501, 76)
	w.want("eye")
	_go(1.5)
	var line = battle._lines[501].line
	for x in [{"m": "board", "board": "eye", "n": 3, "set": [], "less": 5, "out": {"a": 1}, "but": "x"}, {"m": "board", "board": "eye", "n": 3, "set": {"a": 5}, "less": {"a": ["men"], "b": 7}, "out": [5, [], {}], "but": [[], "1", 4]},
			{"m": "board", "board": "other", "n": 1, "set": {"x": 1}}, {"m": "board"}, {"m": "answer", "n": 99, "answer": {"ok": true}}, {"m": "answer", "n": [], "answer": 1}, {"m": "news", "what": 4}, {"m": "answer", "n": 0, "answer": {"ok": true}}, {"m": "hint"}, {"m": "nothing"}]:
		line.put(0, x)
	_go()
	_check("still there", w.state().open and w.board("other").is_empty())


func test_answers_of_any_shape() -> void:
	var w = _far(501, 76)
	_go(1.5)
	for x in [{"ok": false, "code": {}, "why": 5}, {"ok": false, "code": [1]}, {"ok": false}, {"ok": true, "code": 7.0, "why": null}, {"ok": false, "code": true, "why": "no"}]:
		var got := _ask(w, "eye.later")
		_go(0.3)
		battle.answer(tickets[-1], x)
		_go(0.3)
		_check("it comes, with words: %s" % [got], got.size() == 1 and got[0].ok == x.ok and got[0].get("code", "") is String and got[0].get("why", "") is String and (x.ok or got[0].has("code") and got[0].has("why")))
	w.want("eye")
	for may in ["x", {}, [], 5, null]: battle._lines[501].line.put(0, {"m": "board", "board": "eye", "n": 1, "may": may})
	_go()
	_check("still there", w.state().open and w.may_see("eye"))


func test_another_version() -> void:
	var w = _far(501, 76)
	var why := []
	w.closed.connect(why.append)
	var hello: PackedByteArray = S.line.head(S.line.HELLO, 5, 14)
	hello[5] = 99
	var back := []
	_go(0.05)
	battle._came(501, hello)
	battle.tick(STEP)
	for x in net[501].on_way: back.append(x[2])
	_check("told so", back.any(func(b): return b[0] == S.line.NO and b[5] == 1))


func test_who_isnt_in_the_battle() -> void:
	var w = _far(501, 76)
	people.erase(76)
	_go(3.0)
	_check("waits outside", battle.windows().is_empty() and not w.state().open)
	people[76] = {"seat": "god", "side": "blue", "name": "x"}
	_go(2.0)
	_check("comes in", battle.windows().size() == 1 and w.state().open)
	people.erase(76)
	w.ask("eye.act", {"name": "z"})
	_go(0.3)
	_check("out again, and nothing is done for them", battle.windows().is_empty() and did.is_empty())


func test_what_it_costs() -> void:
	for far in [true, false]:
		_anew()
		var w = _far(501, 76) if far else _near()
		for i in 300: things["g%d" % i] = {"men": 8, "side": "blue", "title": "Rifle squad %d" % i, "owner": "ai", "order": "hold", "queue": [{"do": "move", "to": [1, 2]}], "players": true, "why": ""}
		_go(1.5)
		w.want("eye")
		_go(4.0)
		var sent: int = net[1].sent
		var most := 0
		var sum := 0
		for i in 200:
			for j in 15: things["g%d" % (luck.randi() % 300)].men = luck.randi_range(1, 8)
			Wire.clock += STEP
			for n in net: net[n].arrive()
			var from := Time.get_ticks_usec()
			battle.tick(STEP)
			var took := Time.get_ticks_usec() - from
			w.tick(STEP)
			most = maxi(most, took); sum += took
		print("  300 groups, %s: %.2f ms a tick, %.2f at most, %.1f KB a second" % ["far" if far else "near", sum / 200000.0, most / 1000.0, (net[1].sent - sent) / 10240.0])
	_check("done", true)
