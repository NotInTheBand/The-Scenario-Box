extends SceneTree
# Tests of a mod that plays along while the battle runs in a second program (docs/companions.md, "Between your window and the battle"):
# its part over there and its part in the window, with the Box's own door in both, over a made-up line and without the game. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/second_mods.gd

const HOME := "res://scenario_box/"
const S := {"seats": {"boss": {"side": "blue"}}, "with_mods": {"shop": {"goods": 2}}}

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

## One kind of message between the battle's program (1), the player's window (2) and a program that has no business there (3).
class Line extends RefCounted:
	var ends := {}
	func arrive() -> void:
		for e in ends.values():
			var now: Array = e.on_way
			e.on_way = []
			for one in now:
				if e.is_open(): e.heard.call(one[0], one[1])

class Wire extends RefCounted:
	var net: Line
	var me := 1
	var heard := Callable()
	var on_way := []
	func open(f: Callable) -> String:
		heard = f
		return ""
	func is_open() -> bool: return heard.is_valid()
	func close() -> void: heard = Callable()
	func number_of(_one) -> int: return 7
	func unit(_number: int) -> Object: return null
	func peers() -> Dictionary:
		if me != 1: return {1: 0}
		var out := {}
		for n in net.ends:
			if n != 1: out[n] = 0
		return out
	func send(peer: int, data: PackedByteArray, _sure: bool) -> void:
		if is_open() and net.ends.has(peer):
			net.ends[peer].on_way.append([me, data])

class Starter extends RefCounted:
	var window := true
	func window_is_in() -> bool: return window

class Api:
	func on(_e: String, _f: Callable) -> void: pass
	func emit(_e: String, _x = null) -> void: pass

## As much of battle.gd as the door and the two halves of a battle in a second program ask for.
class Battle extends Node:
	signal told(message: Dictionary)
	signal ticked(time: float)
	var second := Starter.new()
	var said_so_far := Callable()
	var load_part: Callable
	var saves
	var companions
	var field = null
	var log_line := Callable()
	var _groups := {}
	var _people := {}
	var _engine = null
	var _adopted := false
	var parts := {}
	var notes := []
	func prepare_second(_start: Dictionary) -> bool: return true
	func begin_second() -> void:
		_engine = RefCounted.new()
		var why: String = await companions.ready(S, {"seat": "boss", "window": false, "leader": true}, {}, parts)
		told.emit({"m": "ready"} if why == "" else {"m": "problem", "text": why})
	func can_again() -> bool: return true
	func again_needs_map() -> String: return ""
	func hear(message: Dictionary) -> void:
		if message.m == "again":             # `_again` in battle.gd
			companions.left()
			told.emit({"m": "left", "then": "again"})
			begin_second()
	func may_save() -> bool: return true
	func scenario() -> Dictionary: return S
	func time() -> float: return 0.0
	func why_not_to(_scenario: String, _carry := {}) -> String: return ""

class Guest extends Node:
	func begin_anew() -> void: pass
	func hear(_message: Dictionary) -> bool: return false
	func leave() -> void: pass

## A mod of two halves, that uses every way to talk that there is.
class Shop extends RefCounted:
	var door
	var about := {}
	var ran := []
	var came_ := []
	var news := []
	var kept := []
	var no := ""
	var bag := 5.0
	var page := 3.0
	var thinks: Array = []               # signals: how long guest_ready or battle_ready takes, one after the other
	func can_be_apart() -> bool: return true
	func battle_ready(a: Dictionary) -> String:
		about = a
		ran.append("battle")
		door.put_board("shop", "bags", {"from": func(who: Dictionary) -> Dictionary: return {who.seat: {"n": bag, "own": who.leader}}})
		return no
	func guest_ready(a: Dictionary) -> String:
		about = a
		ran.append("window")
		door.want("shop", "bags")
		if not thinks.is_empty():
			var until: Array = thinks.pop_front()
			while until.is_empty():
				await Engine.get_main_loop().process_frame
		return ""
	func battle_left() -> void: ran.append("left")
	func joined(who: int, seat: String, _name: String) -> void: ran.append("joined %d %s" % [who, seat])
	func gone(_who: int) -> void: ran.append("gone")
	func came(who: int, bytes: PackedByteArray) -> void: came_.append([who, bytes.get_string_from_utf8()])
	func asked(who: Dictionary, verb: String, with: Dictionary, _ticket: Dictionary) -> Variant:
		bag -= with.n
		door.look_soon("shop", "bags")
		door.tell_all("shop", "everyone", "sold", {"n": with.n})
		return {"ok": who.leader and verb == "buy"}
	func heard(what: String, with: Dictionary) -> void: news.append([what, with])
	func window_save() -> Variant: return {"page": page}
	func window_back(parts: Dictionary) -> void: kept.append(parts)

var catcher := Catcher.new()
var ran := 0
var bad := 0


func _part(path: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = FileAccess.get_file_as_string(HOME + path)
	return s if s.reload() == OK else null


func _initialize() -> void:
	OS.add_logger(catcher)
	for m in get_method_list():
		if m.name.begins_with("test_"):
			var before := bad
			await call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			catcher.errors.clear()
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  not so: " + what)


func _wire(net: Line, me: int) -> Wire:
	var w := Wire.new()
	w.net = net
	w.me = me
	net.ends[me] = w
	return w


func _battle(shop: Shop) -> Battle:
	var b := Battle.new()
	b.load_part = _part
	b.saves = _part("format/saves.gd").new()
	b.companions = _part("game/companions.gd").new()
	b.companions.setup(b)
	shop.door = b.companions
	b.companions.join("shop", shop)
	return b


func _mods_way(b: Battle, joining: RefCounted) -> void:
	var way: RefCounted = _part("game/mod_way.gd").new()
	way.object_of = b.companions.taking_part
	way.why_not = b.saves.why_not_plain
	b.companions.way = way
	joining.add(way)


# Both programs, as main.gd and online.gd set them up.
func _pair(parts := {}, no := "") -> Dictionary:
	var ways := Line.new()
	var mods := Line.new()
	var p := {"there": Shop.new(), "here": Shop.new(), "lines": [ways, mods], "told": []}
	p.there.no = no
	p.battle = _battle(p.there)
	p.battle.parts = parts
	var far: RefCounted = _part("online/joining.gd").new()
	far.setup(_part, func() -> Object: return _wire(ways, 1))
	p.program = _part("online/second_battle.gd").new()
	p.program.setup(p.battle, far)
	_mods_way(p.battle, far)
	p.program.let_mods_in(_part("online/carrier.gd").new(), _wire(mods, 1))

	p.home = _battle(p.here)
	var near: RefCounted = _part("online/joining.gd").new()
	near.setup(_part, func() -> Object: return _wire(ways, 2))
	_mods_way(p.home, near)
	p.carrier = _part("online/carrier.gd").new()
	p.carrier.wire = _wire(mods, 2)
	p.carrier.mods = p.home.companions
	p.carrier.name_of = func(_id: int) -> String: return ""
	p.home.companions.carrier = p.carrier
	p.window = _part("online/second_window.gd").new()
	p.window.guest = Guest.new()
	p.window.log_line = func(text: String) -> void: print("  note: " + text)
	p.window.listen(near)
	p.window.told.connect(func(m: Dictionary) -> void:         # `_far_told` in battle.gd
		p.told.append(m)
		if m.m == "ready":
			p.carrier.begin(["shop"], true)
			p.home.companions.guest_ready(S, {"seat": "boss", "window": true, "leader": true}))
	p.program.prepare({"seal": p.window.way.seal(), "start": {"seat": "boss"}})
	return p


func _run(p: Dictionary, seconds := 1.0) -> void:
	for i in int(seconds / 0.05):
		p.program._process(0.05)
		p.carrier.tick(0.05)
		p.window.joining.tick(0.05)
		p.window._process(0.05)
		for line in p.lines:
			line.arrive()
		if i % 5 == 0:
			await process_frame


func _drop(p: Dictionary) -> void:
	p.home.companions.close()
	p.battle.companions.close()
	p.window.joining.let_go()
	p.program.joining.let_go()
	p.window.guest.free()
	for n in ["window", "program", "battle", "home"]:
		p[n].free()
	for line in p.lines:
		line.ends = {}


func test_both_halves() -> void:
	var p := _pair({"boss": {"shop": {"page": 9.0}}})
	p.window.start()
	await _run(p, 5.0)
	var there: Shop = p.there
	var here: Shop = p.here
	check(there.ran == ["battle", "joined 1 boss"] and here.ran == ["window", "joined 0 "], "each half hears that it is there, and both can talk: %s, %s" % [there.ran, here.ran])
	check(there.about.window == false and here.about.window == true and here.about.leader and here.about.data == {"goods": 2}, "what each is")
	check(here.kept == [{"page": 9.0}], "what the window had kept: %s" % [here.kept])
	check(here.door.has_way() and there.door.has_way() and here.door.board("shop", "bags") == {"boss": {"n": 5.0, "own": true}}, "the board: %s" % [here.door.board("shop", "bags")])
	var got := []
	here.door.ask("shop", "buy", {"n": 2.0}, func(a): got.append(a.ok))
	await _run(p)
	check(got == [true] and here.door.board("shop", "bags").boss.n == 3.0 and here.news == [["sold", {"n": 2.0}]], "a request, what it did, and news: %s %s" % [got, here.news])
	check(here.door.send("shop", 0, "up".to_utf8_buffer()) and there.door.send("shop", 1, "down".to_utf8_buffer(), false), "the older way to talk")
	await _run(p)
	check(there.came_ == [[1, "up"]] and here.came_ == [[0, "down"]], "it arrives: %s %s" % [there.came_, here.came_])
	check(here.door.players("shop") == [{"who": 0, "seat": "", "name": ""}] and here.door.names() == {}, "who is there")
	_drop(p)


# "Play again" in the same program: both halves hear that the last battle is over, and then talk as in the first one.
func test_again() -> void:
	var p := _pair()
	p.window.start()
	await _run(p, 5.0)
	for i in 2:
		p.there.ran.clear()
		p.here.ran.clear()
		p.here.news.clear()
		p.there.bag = 5.0
		p.home.companions.left()             # `_hear_apart` in battle.gd
		p.window.again({"m": "again"}, func() -> void: check(false, "it needs no new program"))
		await _run(p, 5.0)
		check(p.there.ran == ["gone", "left", "battle", "joined 1 boss"] and p.here.ran == ["gone", "left", "window", "joined 0 "], "both leave and come back: %s, %s" % [p.there.ran, p.here.ran])
		var got := []
		p.here.door.ask("shop", "buy", {"n": 2.0}, func(a): got.append(a.ok))
		await _run(p)
		check(got == [true] and p.here.door.board("shop", "bags").boss.n == 3.0 and p.here.news == [["sold", {"n": 2.0}]], "a request, the board and news: %s %s %s" % [got, p.here.door.board("shop", "bags"), p.here.news])
		check(p.here.door.send("shop", 0, "up".to_utf8_buffer()), "the older way")
		await _run(p)
		check(p.there.came_.size() == i + 1, "and it arrives")
	_drop(p)


# The window's half still thinks about the last battle when the next one begins. Its answer to that one says nothing about this.
func test_again_while_it_thinks() -> void:
	var p := _pair()
	var first := []
	var second := []
	p.here.thinks = [first, second]
	p.window.start()
	await _run(p, 3.0)
	p.home.companions.left()
	p.window.again({"m": "again"}, func() -> void: check(false, "it needs no new program"))
	await _run(p, 3.0)
	first.append(true)
	await _run(p, 3.0)
	check(p.here.ran == ["window", "left", "window"], "the answer from before doesn't count: %s" % [p.here.ran])
	second.append(true)
	await _run(p, 3.0)
	check(p.here.ran == ["window", "left", "window", "joined 0 "], "its own does: %s" % [p.here.ran])
	_drop(p)


func test_a_save_and_the_next_map() -> void:
	var p := _pair()
	p.window.start()
	await _run(p, 5.0)
	var got := [null]
	(func() -> void: got[0] = await p.battle.companions.window_parts()).call()
	await _run(p)
	check(got[0] == {"boss": {"shop": {"page": 3.0}}}, "the battle gets what the window keeps: %s" % [got])
	p.told.clear()
	check(p.there.door.save(), "the part over there asks for a save")
	check(p.there.door.travel("shop", "map_2", {"bag": 5}) == "", "and for the next map")
	await _run(p, 3.0)
	check(p.told == [{"m": "mod_saves"}, {"m": "mod_goes", "to": {"scenario": "map_2", "carry": {"shop": {"bag": 5.0}}, "windows": {"boss": {"shop": {"page": 3.0}}}}}], "the window hears both: %s" % [p.told])
	_drop(p)


func test_a_refusal() -> void:
	var p := _pair({}, "The shop is closed.")
	p.window.start()
	await _run(p, 5.0)
	check(p.told == [{"m": "problem", "text": "The shop is closed."}] and p.here.ran.is_empty(), "the reason arrives, and the window's half never hears of it: %s" % [p.told])
	_drop(p)


# A program that found the battle's door before or after the player's window. It speaks as a mod would.
func test_a_stranger() -> void:
	var p := _pair()
	var third := _wire(p.lines[1], 3)
	var heard := []
	third.open(func(_peer: int, bytes: PackedByteArray) -> void: heard.append(bytes))
	third.send(1, PackedByteArray([1, 0, 5]), true)
	await _run(p)
	p.window.start()
	for i in 5:
		third.send(1, PackedByteArray([1, 0, 5]), true)
		third.send(1, PackedByteArray([128, 0, 5, 65]), true)
		await _run(p)
	check(heard.is_empty() and p.there.came_.is_empty() and p.there.ran == ["battle", "joined 1 boss"], "it gets no answer and reaches no mod: %s %s" % [heard, p.there.ran])
	_drop(p)


func test_the_end() -> void:
	for crash in [false, true]:
		var p := _pair()
		p.window.start()
		await _run(p, 5.0)
		if crash:                            # the other program is simply gone
			for line in p.lines:
				line.ends[2].close()
		p.home.companions.left()             # `_far_left` in battle.gd
		p.window.joining.end()
		check(p.here.ran == ["window", "joined 0 ", "gone", "left"] and not p.here.door.has_way(), "the window's half hears that it is over (%s): %s" % [crash, p.here.ran])
		var got := []
		p.here.door.ask("shop", "buy", {}, func(a): got.append(a.ok))
		await _run(p)
		check(got == [false], "and whoever asks then gets an answer: %s" % [got])
		_drop(p)
