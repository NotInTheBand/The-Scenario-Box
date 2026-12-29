extends SceneTree
# Tests of online/joining.gd: the way between windows and battle begins and ends with a match, and so does every part that uses it.
#   godot --headless --no-header --path . --script dev/tests/joining.gd

const HOME := "res://scenario_box/"

## A line between two processes, without a delay. The battle is 1, the window 7.
class Wire extends RefCounted:
	static var ends := {}
	var me := 1
	var heard := Callable()
	func open(f: Callable) -> String:
		heard = f
		ends[me] = self
		return ""
	func is_open() -> bool: return heard.is_valid()
	func close() -> void:
		heard = Callable()
		ends.erase(me)
	func peers() -> Dictionary:
		var other := 7 if me == 1 else 1
		return {other: 700 if me == 1 else 0} if ends.has(other) and is_open() else {}
	func send(peer: int, bytes: PackedByteArray, _sure: bool) -> void:
		if ends.has(peer): ends[peer].heard.call(me, bytes)

## A part that uses it, and notes what it hears.
class Part extends RefCounted:
	var heard := []
	var way
	func battle_begins(way_, scenario: Dictionary) -> void:
		heard.append("battle " + scenario.name)
		way_.door("try", func(who: Dictionary, what: String, _with: Dictionary, _ticket) -> Dictionary: return {"ok": true, "text": "%d %s %s" % [who.who, who.name, what]})
	func battle_ends() -> void: heard.append("battle ends")
	func window_begins(way_, scenario: Dictionary) -> void:
		way = way_
		heard.append("window " + scenario.name)
	func window_ends(why: String) -> void: heard.append("window ends " + why)

class OnlyBattle extends RefCounted:
	var on := 0
	func battle_begins(_way, _scenario: Dictionary) -> void: on += 1
	func battle_ends() -> void: on -= 1

var bad := 0


func _init() -> void:
	_alone()
	_two_processes()
	print("All good." if bad == 0 else "%d failed." % bad)
	quit(mini(bad, 1))


func _check(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s  %s" % ["ok    " if good else "FAILED", what])


func _one(number: int) -> RefCounted:
	var out = load(HOME + "online/joining.gd").new()
	_check("it is there", out.setup(func(path: String): return load(HOME + path), func() -> Wire:
		var w := Wire.new()
		w.me = number
		return w))
	return out


func _who(id: int, own: bool) -> Dictionary:
	return {"seat": "host", "name": "Anna", "leader": true} if own else {"seat": "god", "name": "Ben"} if id == 700 else {}


func _ask(from, what: String, ticks: Array) -> Dictionary:
	var got := []
	from.window.ask(what, {}, func(a: Dictionary) -> void: got.append(a))
	for i in 30:
		for x in ticks:
			x.tick(0.05)
	return got[0] if got.size() == 1 else {"answers": got.size()}


func _alone() -> void:
	var here := _one(1)
	var part := Part.new()
	var other := OnlyBattle.new()
	here.add(part)
	here.add(part)
	here.add(other)
	here.end()
	_check("nothing ends that hasn't begun", part.heard.is_empty())
	here.begin_battle({"name": "one"}, _who)
	_check("battle and window begin, once: %s" % [part.heard], part.heard == ["battle one", "window one"] and other.on == 1)
	_check("our own window is 0", _ask(here, "try.this", [here]).get("text") == "0 Anna try.this")
	here.begin_battle({"name": "two"}, _who)
	_check("another battle ends the first one", part.heard.slice(2) == ["window ends ", "battle ends", "battle two", "window two"] and other.on == 1)
	part.heard = []
	var late := OnlyBattle.new()
	here.add(late)
	here.end("over")
	here.end("again")
	_check("each end comes once, with why: %s" % [part.heard], part.heard == ["window ends over", "battle ends"] and other.on == 0)
	_check("whoever came later has nothing to end", late.on == 0)
	_check("afterwards a request is answered all the same", _ask(here, "try.this", [here]).get("code") == "over")
	here.begin_battle({"name": "three"}, _who, false)
	_check("a battle without a window of its own", here.battle.is_on() and part.heard.slice(2) == ["battle three"])
	var way = here.battle
	here.let_go()
	here.tick(0.05)
	_check("let go", not way.is_on() and part.heard[-1] == "battle ends")


func _two_processes() -> void:
	var host := _one(1)
	var guest := _one(7)
	var there := Part.new()
	var here := Part.new()
	host.add(there)
	guest.add(here)
	host.begin_battle({"name": "far"}, _who)
	guest.begin_window({"name": "far"})
	_check("the friend's window begins, and no battle: %s" % [here.heard], here.heard == ["window far"] and not guest.battle.is_on())
	var said := _ask(guest, "try.this", [host, guest])
	_check("their request arrives with their number: %s" % [said], said.get("text") == "1 Ben try.this")
	_check("the number leads back to the person", host.person(1) == 700 and host.person(2) == 0)
	host.begin_battle({"name": "over there"}, func(_id, _own): return {}, false, {"seal": guest.window.seal(), "who": func(): return {"seat": "lead", "side": "blue", "name": "Own", "leader": true}})
	guest.begin_window({"name": "over there"})
	_check("without the secret nobody gets into a second program", _ask(guest, "try.this", [host, guest]) == {"answers": 0})
	guest.begin_window({"name": "over there"}, true)
	said = _ask(guest, "try.this", [host, guest])
	_check("the player's own window does: %s" % [said], said.get("text") == "1 Own try.this")
	host.end()
	for i in 5:
		guest.tick(0.05)
	_check("the battle is over, so the line is gone", not guest.window.state().open)
	guest.end("The match is over.")
	_check("and the window ends", here.heard[-1] == "window ends The match is over.")
	host.let_go()
	guest.let_go()
