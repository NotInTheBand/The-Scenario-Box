extends SceneTree
# Tests of game/mod_way.gd: a made-up mod with a shop, whose windows ask its part in the battle over a made-up line. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/mod_way.gd [-- part of a test's name]

const HOME := "res://scenario_box/"
const STEP := 0.05
const ID := "corner.shop"            # an id may have dots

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

## The mod. Its rules run where the battle is, its other half only shows. In one process one object is both.
class Shop extends RefCounted:
	var way                          # mod_way.gd
	var purse := {}                  # seat -> money
	var has := {}                    # seat -> [things]
	var seen := []                   # [board, keys] in this window
	var news := []
	var tickets := []
	var asks := 0
	var gives = {"open": "shop"}     # window_save
	var wait: Signal
	func asked(who: Dictionary, verb: String, with: Dictionary, ticket: Dictionary):
		asks += 1
		match verb:
			"trade":                 # all of it or nothing
				var to = with.get("to"); var thing = with.get("thing"); var price = with.get("price")
				if not to is String or not purse.has(to) or to == who.seat or not thing is String or not (price is int or price is float) or not is_finite(price) or price < 0 or price != floorf(price):
					return {"ok": false, "code": "wrong", "why": "That is no trade."}
				if not purse.has(who.seat) or not thing in has[who.seat]:
					return {"ok": false, "code": "gone", "why": "You don't have that any more."}
				if purse[to] < price:
					return {"ok": false, "code": "no", "why": "They can't pay that."}
				has[who.seat].erase(thing); has[to].append(thing)
				purse[to] -= int(price); purse[who.seat] += int(price)
				way.look_soon(ID, "purse")
				way.tell(ID, {"seat": to}, "bought", {"thing": thing})
				return {"ok": true}
			"later":
				tickets.append(ticket)
				return null
			"at_once":
				way.answer(ticket, {"ok": true, "by": "answer"})
				return null
			"waits":
				await wait
				return {"ok": true, "by": "waiting"}
			"rubbish":
				return 7
		return {"ok": false, "code": "no", "why": "The shop doesn't know that."}
	func board_changed(board: String, keys: Array) -> void: seen.append([board, keys])
	func heard(what: String, with: Dictionary) -> void: news.append([what, with])
	func window_save(): return gives

class Silent extends RefCounted:
	var nothing := 0

var catcher := Catcher.new()
var ran := 0
var bad := 0
var luck := RandomNumberGenerator.new()
var net := {}
var battle                           # way_battle.gd
var people := {}
var notes := []
var S := {}
var here := {}                       # id -> object, at the host. Who isn't in it doesn't take part
var way                              # the host's mod_way.gd
var shop: Shop
var sides := []                      # [window, mod_way, Shop] of everybody


func _init() -> void:
	OS.add_logger(catcher)
	for n in ["online/way_line", "online/way_battle", "online/way_window", "game/mod_way", "format/saves"]:
		S[n.get_file()] = load(HOME + n + ".gd")
	var part := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (part.is_empty() or part[0] in m.name):
			_anew()
			call(m.name)
			_over()
	_check("no errors of the engine: %s" % [catcher.errors.slice(0, 4)], catcher.errors.is_empty())
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad else 0)


func _over() -> void:
	for x in sides:
		x[1].end()
		x[0].end()
		x[2].way = null
	battle.end()
	shop.gives = null
	sides = []
	net.clear()


func _check(what: String, good: bool) -> void:
	ran += 1
	if not good:
		bad += 1
		print("FAILED  " + what)


# A host with a window beside the battle in one process, unless `apart`, and two friends.
func _anew(parts := {}, apart := false) -> void:
	luck.seed = 7
	Wire.clock = 0.0
	net = {}
	notes = []
	sides = []
	people = {0: {"seat": "lead", "side": "blue", "name": "Host", "leader": true}}
	battle = S.way_battle.new()
	battle.line_script = S.way_line
	battle.wire = _wire(1, 0)
	battle.who_is = func(id: int, own: bool) -> Dictionary: return people.get(0 if own else id, {})
	battle.log_line = notes.append
	battle.begin()
	shop = Shop.new()
	shop.purse = {"lead": 100, "medic": 50, "scout": 5}
	shop.has = {"lead": ["rifle"], "medic": ["bandage", "stew"], "scout": []}
	here = {ID: shop, "silent": Silent.new()}
	way = S.mod_way.new()
	shop.way = way
	way.battle = battle
	way.object_of = func(id): return here.get(id)
	way.why_not = S.saves.why_not_plain
	way.log_line = notes.append
	if not apart:
		var w = S.way_window.new()
		w.line_script = S.way_line
		w.begin(battle)
		way.window = w
		sides.append([w, way, shop])
	way.begin([ID, "silent"], parts)
	way.put_board(ID, "purse", {"from": func(who): return {"mine": {"money": shop.purse.get(who.seat, 0), "has": shop.has.get(who.seat, [])}}, "every": 0.25})
	way.put_board(ID, "till", {"from": func(_who): return {"till": {"all": 155}}, "may": func(who): return who.leader})
	_far(2, 1002, "medic")
	_far(3, 1003, "scout")
	_go(1.0)


func _wire(number: int, id: int) -> Wire:
	var w := Wire.new()
	w.me = number; w.all = net; w.luck = luck
	net[number] = w
	if number != 1: net[1].ids[number] = id
	return w


# A friend's PC: a window, a mod_way without a battle, and a mod of its own.
func _far(number: int, id: int, seat: String) -> Array:
	people[id] = {"seat": seat, "side": "blue", "name": "Player %d" % id}
	var w = S.way_window.new()
	w.line_script = S.way_line
	w.wire = _wire(number, id)
	w.log_line = notes.append
	w.begin()
	var m = S.mod_way.new()
	var s := Shop.new()
	s.way = m
	m.window = w
	m.object_of = func(i): return s if i == ID else null
	m.why_not = S.saves.why_not_plain
	m.log_line = notes.append
	m.begin([ID, "silent"])
	sides.append([w, m, s])
	return sides[-1]


func _go(seconds := 0.5) -> void:
	for i in roundi(seconds / STEP):
		Wire.clock += STEP
		for n in net: net[n].arrive()
		battle.tick(STEP)
		for x in sides: x[0].tick(STEP)
		for x in sides: x[1].tick(STEP)
		if not sides.any(func(x): return x[1] == way): way.tick(STEP)


func _ask(side: Array, verb: String, with := {}, id := ID) -> Array:
	var got := []
	side[1].ask(id, verb, with, func(a): got.append(a))
	return got


func _is(got: Array, code: String) -> bool:
	return got.size() == 1 and (got[0].ok if code == "ok" else not got[0].ok and got[0].get("code") == code)


# --- Requests ----------------------------------------------------------------------------------------

func test_trade_is_done_once_or_not_at_all() -> void:
	for x in sides: x[1].want(ID, "purse")
	_go()
	var got := _ask(sides[1], "trade", {"to": "lead", "thing": "stew", "price": 30})
	_go()
	_check("a friend sells to the host", _is(got, "ok"))
	_check("things and money changed hands", shop.purse == {"lead": 70, "medic": 80, "scout": 5} and shop.has.lead == ["rifle", "stew"] and shop.has.medic == ["bandage"])
	_check("both see it", sides[0][1].board(ID, "purse").mine.money == 70 and sides[1][1].board(ID, "purse").mine.money == 80)
	_check("only the buyer hears of it", sides[0][2].news == [["bought", {"thing": "stew"}]] and sides[1][2].news.is_empty() and sides[2][2].news.is_empty())
	_check("their window is told which board", sides[1][2].seen[-1] == ["purse", ["mine"]])
	var twice := [_ask(sides[1], "trade", {"to": "lead", "thing": "bandage", "price": 1}), _ask(sides[1], "trade", {"to": "scout", "thing": "bandage", "price": 1})]
	_go()
	_check("one thing can't be sold twice", _is(twice[0], "ok") and _is(twice[1], "gone"))
	got = _ask(sides[0], "trade", {"to": "scout", "thing": "rifle", "price": 6})
	_go()
	_check("nothing changes if one can't pay", _is(got, "no") and shop.has.lead.has("rifle") and shop.purse.scout == 5)
	_check("nothing was made or lost", shop.purse.values().reduce(func(a, b): return a + b) == 155)


func test_a_broken_line_trades_once() -> void:
	for i in 12:
		shop.has.medic = ["stew"]
		shop.has.lead = []
		shop.purse = {"lead": 100, "medic": 50, "scout": 5}
		var asks: int = shop.asks
		var got := _ask(sides[1], "trade", {"to": "lead", "thing": "stew", "price": 10})
		_go(i * STEP)
		net[2].cut()
		_go(1.0)
		net[2].works = true
		_go(8.0)
		_check("cut after %d steps: asked at most once, answered once, all or nothing" % i, shop.asks - asks <= 1 and got.size() == 1 and (shop.purse.lead == 90) == (shop.has.lead == ["stew"]) and shop.purse.lead + shop.purse.medic == 150)


func test_wrong_requests() -> void:
	for with in [{}, {"to": 3}, {"to": "lead", "thing": "stew", "price": -5}, {"to": "medic", "thing": "stew", "price": 1}, {"to": "lead", "thing": [], "price": 1}, {"to": "lead", "thing": "stew", "price": 0.5}]:
		var got := _ask(sides[1], "trade", with)
		_go()
		_check("refused: %s" % with, _is(got, "wrong"))
	var bad_names := []
	for verb in ["", "a.b", "../x", "ä", "x".repeat(80)]: bad_names.append(_ask(sides[1], verb))
	bad_names.append(_ask(sides[1], "trade", {}, "other_mod"))
	_check("a wrong name asks nobody and isn't answered at once", shop.asks == 6 and bad_names.all(func(x): return x.is_empty()))
	_go()
	_check("but with the next tick", bad_names.all(func(x): return _is(x, "wrong")))
	var raw := []
	for what in ["mod", "mod.", "mod..", "mod." + ID, "mod.%s." % ID, "mod.other.trade", "mod.silent.trade", "mod.%s.a.b" % ID, "mods.nothing"]:
		sides[1][0].ask(what, {}, func(a): raw.append([what, a]))
	_go()
	_check("past our own door: nobody answers %s" % [raw.filter(func(x): return x[1].code != "no_door")], raw.size() == 9 and raw.all(func(x): return x[1].code == "no_door"))
	var got := _ask(sides[1], "rubbish")
	_go()
	_check("a mod's nonsense is a no, and is noted", _is(got, "no") and notes.any(func(t): return "rubbish" in t))
	_check("the shop still has everything", shop.purse.lead == 100 and shop.has.medic.size() == 2)


func test_answers_later() -> void:
	var got := _ask(sides[1], "later")
	var at_once := _ask(sides[1], "at_once")
	_go()
	_check("nothing yet", got.is_empty())
	_check("answered from inside", _is(at_once, "ok") and at_once[0].by == "answer")
	way.answer(shop.tickets[0], {"ok": true})
	way.answer(shop.tickets[0], {"ok": false, "code": "no", "why": "Twice"})
	_go()
	_check("the first answer counts", _is(got, "ok"))
	shop.add_user_signal("bell")
	shop.wait = Signal(shop, "bell")
	got = _ask(sides[2], "waits")
	_go()
	_check("a mod may wait", got.is_empty())
	shop.emit_signal("bell")
	_go()
	_check("and answers then", _is(got, "ok") and got[0].by == "waiting")
	_check("nothing is left open", way._open.is_empty())


func test_a_mod_goes_in_the_middle() -> void:
	sides[1][1].want(ID, "purse")
	var got := _ask(sides[1], "later")
	_go()
	here.erase(ID)
	_go()
	_check("what was open is answered", _is(got, "no_door"))
	_check("its board is closed", sides[1][1].board(ID, "purse").is_empty())
	got = _ask(sides[1], "trade")
	_go()
	_check("nobody answers any more", _is(got, "no_door"))
	here[ID] = shop
	got = _ask(sides[1], "trade", {"to": "lead", "thing": "stew", "price": 1})
	_go()
	_check("it comes back", _is(got, "ok") and sides[1][1].board(ID, "purse").mine.money == 51)
	got = _ask(sides[1], "later")
	_go()
	way.end()
	_go()
	_check("the battle's end answers, too", _is(got, "over"))
	got = _ask(sides[0], "trade")
	_go(STEP)
	_check("and so does asking afterwards", _is(got, "over"))


# The battle runs in another process: the host's window comes over the line, and the battle's own mod_way has no window.
func test_the_host_apart() -> void:
	_over()
	_anew({}, true)
	var host := _far(4, 1004, "lead")
	people[1004].leader = true
	host[1].want(ID, "till")
	_go(1.0)
	_check("the leader's board", host[1].has_in(ID, "till", 0) and not host[1].board(ID, "till").is_empty())
	var got := _ask(host, "trade", {"to": "medic", "thing": "rifle", "price": 50})
	_go()
	_check("asks like everybody", _is(got, "ok") and shop.purse.lead == 150)
	var none := []
	way.ask(ID, "trade", {}, func(a): none.append(a))
	way.fetch(func(p): none.append(p))
	_go(STEP)
	_check("the battle's half has no window to ask from", none.is_empty())
	var kept := _gather()
	_go()
	_check("three windows, three parts", kept.size() == 1 and kept[0].size() == 3)
	way.end()
	_check("and hears so at the end", none.size() == 1 and none[0].code == "over")


# The mods get ready before the way begins (online/joining.gd), or after it.
func test_the_way_comes_later() -> void:
	_over()
	for later in [true, false]:
		_anew({"lead": {ID: {"page": 2.5}}}, true)
		var w = S.way_window.new()
		w.line_script = S.way_line
		way.end()
		way.battle = null
		if not later:
			way.battle_begins(battle)
			w.begin(battle)
			way.window_begins(w)
		way.begin([ID], {"lead": {ID: {"page": 2.5}}})
		_check("a board", way.put_board(ID, "purse", {"from": func(who): return {"mine": {"money": shop.purse.get(who.seat, 0)}}}))
		way.want(ID, "purse")
		var got := []
		way.ask(ID, "trade", {"to": "medic", "thing": "rifle", "price": 50}, func(a): got.append(a))
		way.fetch(func(p): got.append(p))
		if later:
			_go()
			_check("nothing yet", got.is_empty() and way.board(ID, "purse").is_empty())
			way.battle_begins(battle)
			w.begin(battle)
			way.window_begins(w)
		sides.append([w, way, shop])
		_go()
		_check("then all of it (way later: %s): %s" % [later, got], got.size() == 2 and got.any(func(x): return x.get("ok") == true) and got.has({ID: {"page": 2.5}}) and way.board(ID, "purse").mine.money == 150)
		got = _ask(sides[-1], "later")
		_go()
		way.window_ends("")
		way.battle_ends()
		_go()
		_check("the way ends before the mods do", _is(got, "over") and way.window == null)
		_over()
	_anew()


func test_boards() -> void:
	for x in sides:
		x[1].want(ID, "till")
		x[1].want(ID, "purse")
	_go()
	_check("only the leader sees the till: %s" % [sides.map(func(x): return x[1].board(ID, "till"))], sides[0][1].board(ID, "till") == {"till": {"all": 155.0}} and sides[1][1].board(ID, "till").is_empty())
	_check("whether all of it has come", sides[1][1].has_board(ID, "purse") and not sides[1][1].has_board(ID, "nothing"))
	sides[1][1].care(ID, "purse", ["mine", 5])
	sides[1][1].care("other", "purse", ["mine"])
	_check("each their own purse", sides[1][1].board(ID, "purse").mine.money == 50 and sides[2][1].board(ID, "purse").mine.money == 5)
	sides[2][1].want(ID, "purse", false)
	_go()
	var seen: int = sides[2][2].seen.size()
	shop.purse.scout = 9
	_go()
	_check("no news of a board nobody wants", sides[2][2].seen.size() == seen)
	_check("a board needs something to show", not way.put_board(ID, "empty", {}) and not way.put_board("other", "x", {"from": func(_w): return {}}))
	way.put_board(ID, "odd", {"from": func(_w): return 3})
	sides[1][1].want(ID, "odd")
	_go()
	_check("a board that isn't one is empty", sides[1][1].board(ID, "odd").is_empty())


# --- Saves -------------------------------------------------------------------------------------------

func _gather() -> Array:
	var got := []
	way.gather(func(parts): got.append(parts))
	return got


func test_what_windows_keep() -> void:
	sides[1][2].gives = {"open": "map", "zoom": 1.5}
	sides[2][2].gives = null
	var got := _gather()
	_check("it waits for the windows", got.is_empty())
	_go()
	_check("each window's part, by its role", got.size() == 1 and got[0].get("lead") == {ID: {"open": "shop"}} and got[0].get("medic") == {ID: {"open": "map", "zoom": 1.5}} and not got[0].has("scout"))
	_over()
	_anew(got[0])
	var back := []
	for x in sides: x[1].fetch(func(p): back.append(p))
	_go()
	_check("and gets it back, nobody else's: %s" % [back], back.size() == 3 and back.has({ID: {"open": "map", "zoom": 1.5}}) and back.has({ID: {"open": "shop"}}) and back.has({}))
	net[2].cut()
	got = _gather()
	_go()
	_check("whoever is gone keeps what they had", got.size() == 1 and got[0].medic == {ID: {"open": "map", "zoom": 1.5}})


func test_a_save_does_not_wait_for_ever() -> void:
	net[2].takes = 10.0
	net[1].takes = 10.0
	var got := _gather()
	_go(1.5)
	_check("not before two seconds", got.is_empty())
	_go(0.6)
	_check("then without them", got.size() == 1 and got[0].has("lead") and not got[0].has("medic"))
	_go(1.0)
	_check("only once", got.size() == 1)
	var first := _gather()
	var second := _gather()
	_go(2.5)
	_check("two saves at once both end", first.size() == 1 and second.size() == 1)


func test_what_can_not_be_kept() -> void:
	sides[1][2].gives = {"text": "x".repeat(47 * 1024)}
	sides[2][2].gives = {"text": "ä".repeat(30 * 1024)}
	shop.gives = {"node": shop}
	var got := _gather()
	_go(2.5)
	_check("48 KB arrive in time", got.size() == 1 and got[0].has("medic"))
	_check("too much and no data are left out", got.size() == 1 and not got[0].has("scout") and not got[0].has("lead"))
	_check("and noted", notes.any(func(t): return "too large" in t))
	var raw := []
	sides[1][0].ask("mods.part", {"save": 1, "mod": ID, "state": {"a": 1.5}}, func(a): raw.append(a))
	_go()
	_check("nobody hands over what nobody asked for", _is(raw, "no"))
	sides[1][2].gives = {"a": 1.5}
	got = _gather()
	for with in [{}, {"save": 2, "mod": "other", "state": {}}, {"save": 2, "mod": 5, "state": {}}, {"save": 2, "mod": "silent", "state": [1]}]:
		sides[1][0].ask("mods.part", with, func(a): raw.append(a))
	_go(2.5)
	_check("wrong parts are refused: %s" % [raw], raw.size() == 5 and raw.all(func(a): return not a.ok))
	_check("the right one still counts: %s" % [str(got).left(300)], got.size() == 1 and got[0].medic == {ID: {"a": 1.5}})
