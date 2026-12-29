extends SceneTree
# Tests of online/carrier.gd (what mods that play along say to each other in a match) and game/wire.gd. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/carrier.gd

const HOME := "res://scenario_box/"

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

## The connection of a match. The host is 1, guests have large numbers. What isn't sure can get lost.
class Wire extends RefCounted:
	var all: Dictionary              # number -> Wire
	var me := 1
	var steam := {}                  # number -> Steam number
	var heard: Callable
	var works := true
	var loses := 0.0
	var luck: RandomNumberGenerator
	var on_way := []
	func steam_of() -> int: return all[1].steam[me]
	var sent := 0
	func open(f: Callable) -> String:
		if not works: return "There is no match."
		heard = f
		return ""
	func is_open() -> bool: return works and heard.is_valid()
	func close() -> void: heard = Callable()
	func peers() -> Dictionary:
		if not works: return {}
		if me != 1: return {1: 0} if all[1].works else {}
		var out := {}
		for n in all:
			if n != 1 and all[n].works: out[n] = steam[n]
		return out
	func send(peer: int, bytes: PackedByteArray, sure: bool) -> void:
		sent += bytes.size()
		if all.has(peer) and (sure or luck.randf() >= loses): all[peer].on_way.append([me, bytes])
	func arrive() -> void:
		var now := on_way
		on_way = []
		for x in now:
			if works and heard.is_valid(): heard.call(x[0], x[1])

## A mod that plays along, on one computer.
class Friend extends RefCounted:
	var heard := []
	var there := {}
	var does := Callable()
	func joined(who: int, seat: String, name: String) -> void:
		heard.append(["joined", who, seat, name]); there[who] = true
	func gone(who: int) -> void:
		heard.append(["gone", who]); there.erase(who)
	func came(who: int, bytes: PackedByteArray) -> void:
		heard.append(["came", who, bytes])
		if does.is_valid(): does.call(who, bytes)
	func texts() -> Array: return heard.filter(func(x): return x[0] == "came").map(func(x): return x[2].get_string_from_utf8())

class Mods extends RefCounted:
	var all := {}                    # id -> Friend
	func can_talk(id: String) -> bool: return all.has(id)
	func tell(id: String, what: String, with: Array) -> void:
		if all.has(id): all[id].callv(what, with)

class PC extends RefCounted:
	var wire: Wire
	var mods := Mods.new()
	var line
	var notes := []

var catcher := Catcher.new()
var ran := 0
var bad := 0
var luck := RandomNumberGenerator.new()
var net := {}
var seats := {}                      # Steam number -> seat
var host: PC


func _init() -> void:
	OS.add_logger(catcher)
	var part := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (part.is_empty() or part[0] in m.name):
			luck.seed = 7
			net = {}
			seats = {}
			host = _pc(1, 0)
			host.line.begin(["zoo", "bags"], false)
			call(m.name)
	_check("no errors of the engine: %s" % [catcher.errors.slice(0, 4)], catcher.errors.is_empty())
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad else 0)


func _check(what: String, good: bool) -> void:
	ran += 1
	if not good:
		bad += 1
		print("FAILED  " + what)


func _pc(number: int, steam: int) -> PC:
	var pc := PC.new()
	pc.wire = Wire.new()
	pc.wire.me = number; pc.wire.all = net; pc.wire.luck = luck
	net[number] = pc.wire
	pc.line = load(HOME + "online/carrier.gd").new()
	pc.line.wire = pc.wire; pc.line.mods = pc.mods
	pc.line.present = func() -> Dictionary: return seats
	pc.line.name_of = func(id: int) -> String: return "Host" if id == 0 else "Player %d" % id
	pc.line.log_line = pc.notes.append
	if steam != 0:
		net[1].steam[number] = steam
		seats[steam] = "seat%d" % steam
		pc.line.begin(["bags", "zoo"], true)        # the order in the file doesn't matter
	pc.mods.all = {"zoo": Friend.new(), "bags": Friend.new()}
	return pc


func _go(pcs: Array, seconds := 0.5) -> void:
	for i in int(seconds / 0.05):
		for n in net.keys(): net[n].arrive()
		for pc in pcs: pc.line.tick(0.05)


func test_talking() -> void:
	var a := _pc(501, 76); var b := _pc(502, 77)
	var all := [host, a, b]
	_check("nobody there yet", not host.line.send("zoo", 1, "x".to_utf8_buffer(), true) and host.line.players("zoo").is_empty())
	_go(all)
	var h: Friend = host.mods.all.zoo
	_check("the host hears of both: %s" % [h.heard], h.heard == [["joined", 1, "seat76", "Player 76"], ["joined", 2, "seat77", "Player 77"]])
	_check("a guest hears of the host: %s" % [a.mods.all.zoo.heard], a.mods.all.zoo.heard == [["joined", 0, "", "Host"]])
	_check("no Steam number in the list", host.line.players("zoo") == [{"who": 1, "seat": "seat76", "name": "Player 76"}, {"who": 2, "seat": "seat77", "name": "Player 77"}])
	_check("sent", host.line.send("zoo", 2, "for b".to_utf8_buffer(), true) and a.line.send("zoo", 0, "from a".to_utf8_buffer(), true) and host.line.send("bags", 1, "bag".to_utf8_buffer(), true))
	_go(all)
	_check("only b got it", b.mods.all.zoo.texts() == ["for b"] and a.mods.all.zoo.texts().is_empty() and b.mods.all.bags.texts().is_empty())
	_check("the other mod got its own", a.mods.all.bags.texts() == ["bag"])
	_check("and the host knows from whom", h.heard[-1] == ["came", 1, "from a".to_utf8_buffer()])
	_check("guests don't reach each other", not a.line.send("zoo", 2, "x".to_utf8_buffer(), true) and not a.line.send("zoo", 1, "x".to_utf8_buffer(), true))
	_check("nor a mod that isn't in the scenario", not host.line.send("other", 1, "x".to_utf8_buffer(), true))
	_check("nothing isn't a message", not host.line.send("zoo", 1, PackedByteArray(), true))


func test_order_and_size() -> void:
	var a := _pc(501, 76)
	var all := [host, a]
	_go(all)
	net[1].loses = 0.5
	for i in 300:
		host.line.send("zoo", 1, ("s%d" % i).to_utf8_buffer(), true)
		host.line.send("zoo", 1, ("u%d" % i).to_utf8_buffer(), false)
		_go(all, 0.05)
	var got: Array = a.mods.all.zoo.texts()
	_check("what is sure comes, in order", got.filter(func(t): return t[0] == "s") == range(300).map(func(i): return "s%d" % i))
	_check("some of the rest is lost (%d)" % got.filter(func(t): return t[0] == "u").size(), got.filter(func(t): return t[0] == "u").size() in range(90, 210))
	var large := PackedByteArray(); large.resize(64 * 1024)
	_check("64 KB from the host", host.line.send("zoo", 1, large, true))
	_check("no more", not host.line.send("zoo", 1, large + PackedByteArray([1]), true))
	_go(all)
	_check("all of it came", a.mods.all.zoo.heard[-1][2] == large)
	_check("8 KB from a guest", a.line.send("zoo", 0, large.slice(0, 8192), true) and not a.line.send("zoo", 0, large.slice(0, 8193), true))


func test_beside() -> void:
	var a := _pc(501, 76)
	var all := [host, a]
	host.line.begin(["zoo", "bags"], false, true)
	a.line.begin(["zoo", "bags"], true, true)
	_go(all)
	var one := PackedByteArray(); one.resize(12 * 1024)
	var went := 0
	for i in 500:                       # 240 KB a second for 25 s, more than what is at hand
		went += int(host.line.send("zoo", 1, one, true))
		_go(all, 0.05)
	var got: int = a.mods.all.zoo.heard.filter(func(x): return x[0] == "came").size()
	_check("ten times as much between two programs on one PC (%d, %d)" % [went, got], went == 500 and got >= 498 and a.notes.is_empty())
	host.line.begin(["zoo", "bags"], false)
	a.line.begin(["zoo", "bags"], true)
	_go(all)
	went = 0
	for i in 500:
		went += int(host.line.send("zoo", 1, one, true))
		_go(all, 0.05)
	_check("and the next match with a friend has what it always had (%d)" % went, went in range(80, 100))


func test_too_much() -> void:
	var a := _pc(501, 76); var b := _pc(502, 77)
	var all := [host, a, b]
	_go(all)
	var large := PackedByteArray(); large.resize(64 * 1024)
	var went := 0
	for i in 100: went += int(host.line.send("zoo", 1, large, true))
	_check("not more than 256 KB at once (%d)" % went, went in [3, 4])
	_check("the other guest has room", host.line.send("zoo", 2, large, true))
	var before: int = net[1].sent
	for i in 200:
		_go(all, 0.05)
		while host.line.send("zoo", 1, large.slice(0, 1000), true): pass
	_check("32 KB a second (%d)" % ((net[1].sent - before) / 10240), (net[1].sent - before) / 10240 in range(28, 36))
	_go(all, 10.0)
	var small := 0
	for i in 5000: small += int(host.line.send("zoo", 2, PackedByteArray([1]), true))
	var had: int = b.mods.all.zoo.heard.size()
	_go(all)
	_check("1,000 small ones at once, and all arrive (%d)" % small, small == 1000 and b.mods.all.zoo.heard.size() == had + small)
	_check("nobody was cut off", a.mods.all.zoo.there.has(0) and host.mods.all.zoo.there.size() == 2)


func test_rude() -> void:
	var a := _pc(501, 76); var b := _pc(502, 77)
	var all := [host, a, b]
	_go(all)
	var h: Friend = host.mods.all.zoo
	# What a changed program could send.
	for bytes in [[], [0], [0, 0], [0, 9, 0, 1], [200, 1, 0, 1], [2, 1, 0], [2, 1, 5], [3, 1, 77], [0, 1, 88, 1], [255, 255, 255]]:
		net[501].send(1, PackedByteArray(bytes), true)
	_go(all)
	_check("nonsense isn't heard", h.texts().is_empty() and h.there.size() == 2)
	var huge := PackedByteArray(); huge.resize(9000); huge[1] = 1
	net[501].send(1, huge, true)
	_go(all)
	_check("too large isn't heard", h.texts().is_empty())
	for i in 20000: net[501].send(1, PackedByteArray([0, 1, 0, 65]), false)
	b.line.send("zoo", 0, "hello".to_utf8_buffer(), true)
	_go(all, 0.1)
	_go(all)
	_check("a flood is cut to a few (%d)" % h.texts().size(), h.texts().size() < 900 and h.there.size() == 2)
	b.line.send("zoo", 0, "hello".to_utf8_buffer(), true)
	_go(all)
	_check("the others are still heard", "hello" in h.texts())
	for i in 3000: net[501].send(1, PackedByteArray([128, 1, 0, 65]), true)
	_go(all)
	_check("a flood that had to arrive ends the line: %s" % [host.notes], not h.there.has(1) and h.there.has(2) and host.notes.size() == 1 and not "76" in host.notes[0])
	_go(all, 5.0)
	_check("and it stays so in this match", h.there.size() == 1)
	_check("the other mod goes on", host.mods.all.bags.there.has(1))
	for i in 500: net[502].send(1, PackedByteArray([1, 1, i % 256]), true)
	_go(all, 1.0)
	_check("whoever begins again and again is one player: %s" % [h.there], h.there.size() == 1)


func test_gone_and_back() -> void:
	var a := _pc(501, 76); var b := _pc(502, 77)
	_go([host, a, b])
	var h: Friend = host.mods.all.zoo
	net[501].works = false
	_go([host, a, b])
	_check("both sides hear it", not h.there.has(1) and h.there.has(2) and a.mods.all.zoo.heard[-1] == ["gone", 0])
	_check("sending says no", not host.line.send("zoo", 1, "x".to_utf8_buffer(), true) and not a.line.send("zoo", 0, "x".to_utf8_buffer(), true))
	net.erase(501); a.line.end()
	var again := _pc(733, 76)
	_go([host, again, b])
	_check("who comes back has a new number: %s" % [h.heard[-1]], h.heard.slice(-2) == [["gone", 1], ["joined", 3, "seat76", "Player 76"]])
	seats[76] = "other"
	_go([host, again, b])
	_check("another role: gone and there again", h.heard.slice(-2) == [["gone", 3], ["joined", 4, "other", "Player 76"]] and again.mods.all.zoo.there.has(0))
	seats.erase(76)
	_go([host, again, b])
	_check("out of the lobby: gone on both sides", not h.there.has(4) and not again.mods.all.zoo.there.has(0))
	host.line.end()
	_check("the end of the match: everybody is gone", h.there.is_empty() and not net[1].is_open())
	host.line.end()
	_check("once", h.heard.filter(func(x): return x == ["gone", 2]).size() == 1)


func test_mod_comes_late() -> void:
	host.mods.all = {}
	var a := _pc(501, 76)
	_go([host, a], 3.0)
	_check("the host's isn't ready: nobody there", a.mods.all.zoo.heard.is_empty())
	host.mods.all = {"zoo": Friend.new()}
	_go([host, a], 3.0)
	_check("now it is", a.mods.all.zoo.there.has(0) and host.mods.all.zoo.there.has(1) and a.mods.all.bags.heard.is_empty())
	# The guest's is loaded anew.
	a.mods.all.erase("zoo")
	_go([host, a])
	_check("switched off at the guest", not host.mods.all.zoo.there.has(1))
	a.mods.all.zoo = Friend.new()
	_go([host, a], 3.0)
	_check("there again", host.mods.all.zoo.there.has(1) and a.mods.all.zoo.there.has(0))
	host.line.send("zoo", 1, "x".to_utf8_buffer(), true)
	_go([host, a])
	_check("and it hears", a.mods.all.zoo.texts() == ["x"])
	host.mods.all.erase("zoo")
	_go([host, a])
	_check("switched off at the host", a.mods.all.zoo.heard[-1] == ["gone", 0])


func test_drop() -> void:
	var a := _pc(501, 76); var b := _pc(502, 77)
	_go([host, a, b])
	host.line.send("zoo", 1, "another version".to_utf8_buffer(), true)
	host.line.drop("zoo", 1)
	_go([host, a, b], 5.0)
	_check("the last words still arrive, then it is over: %s" % [a.mods.all.zoo.heard], a.mods.all.zoo.heard.slice(1) == [["came", 0, "another version".to_utf8_buffer()], ["gone", 0]])
	_check("only for them and this mod", host.mods.all.zoo.there.keys() == [2] and host.mods.all.bags.there.size() == 2)
	host.line.drop("zoo", 9); host.line.drop("other", 1)


func test_left_while_hearing() -> void:
	var a := _pc(501, 76)
	_go([host, a])
	a.mods.all.zoo.does = func(_w, _b): a.line.end()
	for i in 5: host.line.send("zoo", 1, "x".to_utf8_buffer(), true)
	_go([host, a])
	_check("it left at the first: %s" % [a.mods.all.zoo.heard], a.mods.all.zoo.heard.slice(1) == [["came", 0, "x".to_utf8_buffer()], ["gone", 0]])
	a.mods.all.zoo.does = Callable()
	host.line.end()
	host.line.begin([], false)
	host.line.tick(0.1)
	_check("a scenario without such mods never opens anything", not net[1].is_open())


# Anything can happen at any time, and afterwards both sides agree on who is there.
func test_at_random() -> void:
	for round_ in 40:
		luck.seed = 100 + round_
		net = {}; seats = {}
		host = _pc(1, 0)
		host.line.begin(["zoo", "bags"], false)
		var pcs := [host, _pc(501, 76), _pc(502, 77), _pc(503, 78)]
		for i in 150:
			var pc: PC = pcs[luck.randi_range(0, 3)]
			match luck.randi_range(0, 9):
				0: pc.mods.all.erase("zoo")
				1:
					if not pc.mods.all.has("zoo"): pc.mods.all.zoo = Friend.new()
				2: if pc != host: pc.wire.works = false
				3: pc.wire.works = true
				4: if pc != host: seats[pc.wire.steam_of()] = "seat%d" % luck.randi_range(1, 3)
				_: pc.line.send("zoo", luck.randi_range(0, 3), "hi".to_utf8_buffer(), luck.randf() < 0.5)
			_go(pcs, 0.05 * luck.randi_range(1, 4))
		for pc in pcs:
			pc.wire.works = true
			if not pc.mods.all.has("zoo"): pc.mods.all.zoo = Friend.new()
		_go(pcs, 6.0)
		var both: Array = host.line.players("zoo").map(func(p): return p.who)
		_check("round %d: all are there, and nobody twice: %s %s" % [round_, host.mods.all.zoo.there, both], host.mods.all.zoo.there.size() == 3 and host.mods.all.zoo.there.keys().all(func(w): return w in both) and pcs.slice(1).all(func(p): return p.mods.all.zoo.there.has(0)))
		for pc in pcs: pc.mods.all.zoo.heard.clear()
		for p in host.line.players("zoo"): host.line.send("zoo", p.who, "end".to_utf8_buffer(), true)
		_go(pcs)
		_check("round %d: and hear" % round_, pcs.slice(1).all(func(p): return p.mods.all.zoo.texts() == ["end"]))


# game/wire.gd with a made-up session of the game.
class Session extends Node:
	var handlers := {}
	var clients := {}
	var stage := 0
	var out := []
	func send(b: StreamPeerBuffer, to := 0, light := false) -> void: out.append([b.data_array, to, light])

class Field extends RefCounted:
	var net: GDScript
	var lacks := []
	class Man: var number := 0
	class NetGame:
		var all := {}
		func id_of(x) -> int: return x.number
		func obj(n: int): return all.get(n)
	class Game: var net_game := NetGame.new()
	var the_game := Game.new()
	func game(): return the_game
	func is_man(x) -> bool: return x is Man
	func script(p: String) -> GDScript: return net if p == "core/net.gd" else Man
	func missing(_n, _v, _g) -> Array: return lacks

func test_wire() -> void:
	var f := Field.new()
	f.net = GDScript.new()
	f.net.source_code = "extends RefCounted\nenum Stage {NONE, LIVE}\nenum Msg {A = 1, B = 30}\nstatic var session = null\nstatic var is_ := 0\nstatic func is_host(): return is_ == 1\nstatic func is_client(): return is_ == 2\n"
	f.net.reload()
	var w = load(HOME + "game/wire.gd").new()
	w.field = f
	var got := []
	_check("no match", w.open(func(p, b): got.append([p, b])) != "" and not w.is_open() and w.peers().is_empty())
	var s := Session.new()
	f.net.session = s; f.net.is_ = 1
	s.clients = {5: {"stage": 1, "steam_id": 99}, 6: {"stage": 0, "steam_id": 98}, 7: {"stage": 1}}
	_check("open", w.open(func(p, b): got.append([p, b])) == "" and s.handlers.size() == 1)
	_check("only those who are in: %s" % w.peers(), w.peers() == {5: 99, 7: 0})
	w.send(5, PackedByteArray([1, 2]), true)
	w.send(5, PackedByteArray([3]), false)
	_check("sent as one of the game's: %s" % [s.out], s.out == [[PackedByteArray([101, 1, 2]), 5, false], [PackedByteArray([101, 3]), 5, true]])
	var b := StreamPeerBuffer.new(); b.data_array = PackedByteArray([8, 9])
	s.handlers[101].call(5, b)
	_check("heard", got == [[5, PackedByteArray([8, 9])]])
	var man = Field.Man.new(); man.number = 12
	f.the_game.net_game.all = {12: man, 13: RefCounted.new()}
	_check("a man's number, and back", w.number_of(man) == 12 and w.unit(12) == man and w.unit(13) == null and w.unit(14) == null and w.unit(0) == null and w.number_of(null) == 0)
	w.close()
	_check("outside of a match nobody has one", w.number_of(man) == 0 and w.unit(12) == null)
	_check("everything is back", s.handlers.is_empty() and not w.is_open())
	s.handlers[101] = func(_a, _b): pass
	_check("somebody else has our number: theirs stays", w.open(got.append) != "" and s.handlers.size() == 1)
	w.close()
	_check("also on closing", s.handlers.size() == 1)
	s.handlers.clear()
	f.net.is_ = 2; s.stage = 1
	w.open(func(p, x): got.append([p, x]))
	s.handlers[101].call(5, b)
	_check("a guest hears only the host", got.size() == 1 and w.peers() == {1: 0})
	s.free()
	_check("the game's part is gone", not w.is_open() and w.peers().is_empty())
	w.close()
	f.lacks = ["core/net.gd: send"]
	_check("an update took something away", "send" in w.open(got.append))
