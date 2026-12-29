extends SceneTree
# Tests of a match with others whose battle runs in a second program (docs/second-program.md, "With others"): the battle, the host's
# window and a friend's window, over a made-up line and without the game. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/second_match.gd

const HOME := "res://scenario_box/"
const HOST := 76561198000000001          # as long as a real one, because that is where whole numbers get lost
const FRIEND := 76561198000000002

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

## The battle is 1, the host's window 2, the friend's 3.
class Net extends RefCounted:
	var ends := {}
	var bytes := {}                      # to whom -> how much
	func arrive() -> void:
		for e in ends.values():
			var now: Array = e.on_way
			e.on_way = []
			for one in now:
				if e.is_open(): e.heard.call(one[0], one[1])

class Wire extends RefCounted:
	var net
	var me := 1
	var steam := 0
	var heard := Callable()
	var on_way := []
	func open(f: Callable) -> String:
		heard = f
		return ""
	func is_open() -> bool: return heard.is_valid()
	func close() -> void: heard = Callable()
	func number_of(_unit) -> int: return 0
	func unit(_number: int): return null
	func peers() -> Dictionary:
		if me != 1: return {1: 0}
		var out := {}
		for n in net.ends:
			if n != 1: out[n] = net.ends[n].steam
		return out
	func send(peer: int, data: PackedByteArray, _sure: bool) -> void:
		if is_open() and net.ends.has(peer):
			net.bytes[peer] = net.bytes.get(peer, 0) + data.size()
			net.ends[peer].on_way.append([me, data])

class Starter extends RefCounted:
	var window := false
	var all_in := false
	var team_of := Callable()
	func window_is_in() -> bool: return window
	func others_are_in() -> bool: return all_in
	func put_on_sides(f: Callable) -> void: team_of = f

class Battle extends Node:
	signal told(message: Dictionary)
	signal ticked(time: float)
	var second := Starter.new()
	var said_so_far := Callable()
	var heard := []
	var begun := 0
	var shows := [{"m": "goal", "goal": "hold", "state": "open"}]
	var asked := []
	func prepare_second(_start: Dictionary) -> bool: return true
	func begin_second() -> void:
		begun += 1
		told.emit({"m": "ready"})
	func hear(message: Dictionary) -> void: heard.append(message)
	func may_save() -> bool: return false
	var places := {}
	func scenario() -> Dictionary: return {"seats": {"boss": {"side": "blue"}, "mate": {"side": "blue"}}, "places": places, "people": {}}
	func picture() -> Array: return shows
	func where(_what: String, _n := ""): return [5.0, 0.0, 7.0]
	func words(t) -> String: return str(t)
	func not_theirs(seat: String) -> Dictionary:
		asked.append(seat)
		return {"men": [4, 5, 6, 90], "vehicles": [12]} if seat == "mate" else {"men": [], "vehicles": []}
	func borrowed(seat: String) -> Dictionary: return {"guards": true} if seat == "mate" else {}

class Guest extends Node:
	func hear(message: Dictionary) -> bool: return message.m == "ruins"
	func where(what: String, n: String): return [what, n]
	func leave() -> void: pass
	func take(_scenario, _second) -> void: pass

var _failed := 0
var _catcher := Catcher.new()


func _load(path: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = FileAccess.get_file_as_string(HOME + path)
	return s if s.reload() == OK else null


func _is(good: bool, what: String) -> void:
	if not good:
		_failed += 1
		print("FAILED: " + what)


func _wire(net: Net, me: int, steam := 0) -> Wire:
	var w := Wire.new()
	w.net = net
	w.me = me
	w.steam = steam
	net.ends[me] = w
	return w


func _init() -> void:
	OS.add_logger(_catcher)
	_match()
	for e in _catcher.errors:
		_is(false, e)
	print("All passed." if _failed == 0 else "%d failed." % _failed)
	quit(0 if _failed == 0 else 1)


func _match() -> void:
	var net := Net.new()
	var a := _wire(net, 1)
	var b := _wire(net, 2, HOST)
	var c := _wire(net, 3, FRIEND)
	var eye = _load("online/gods_eye.gd").new()
	# --- the battle
	var battle := Battle.new()
	var ears: RefCounted = _load("online/joining.gd").new()
	ears.setup(_load, func(): return a)
	var there: Node = _load("online/second_battle.gd").new()
	there.setup(battle, ears)
	there.signs = _load("online/gods_eye.gd").new()
	there.signs.battle = battle
	there.match_ = _load("online/second_match.gd").new()
	there.match_.battle = battle
	there.match_.signs = there.signs
	there.match_.way = ears.battle
	# --- the host's window
	var people := {
		str(HOST): {"seat": "boss", "side": "blue", "name": "Host", "team": 0, "in": true, "leader": true, "eye": {"why": "", "may": ["units"], "of_role": [], "can_ask": true}},
		str(FRIEND): {"seat": "mate", "side": "blue", "name": "Friend", "team": 1, "in": false, "leader": false, "eye": {"why": "They aren't in this battle.", "may": [], "can_ask": false}}}
	var given := {"people": people, "calls": {"here": 1, "late": [], "heavy": false, "calls": [{"who": 7, "name": "Friend", "ago": 0.0}], "muted": []}}
	var box: RefCounted = _load("online/second_match.gd").new()
	box.signs = eye
	box.me = str(HOST)
	box.list = func() -> Dictionary: return given.duplicate(true)
	var mouth: RefCounted = _load("online/joining.gd").new()
	mouth.setup(_load, func(): return b)
	var here: Node = _load("online/second_window.gd").new()
	here.guest = Guest.new()
	here.listen(mouth)
	here.log_line = func(text: String) -> void: print("  note: " + text)
	var told := []
	here.told.connect(func(m): told.append(m))
	# --- the friend's window
	var friend: RefCounted = _load("online/joining.gd").new()
	friend.setup(_load, func(): return c)
	var leaked := []
	friend.window.news.connect(func(what: String, _with: Dictionary) -> void: leaked.append(what))
	friend.window.hinted.connect(func(what: String, _with: Dictionary) -> void: leaked.append(what))
	friend.window.show_seal = func(seal: String) -> void: people[str(FRIEND)]["seal"] = seal      # online.gd: over the lobby
	# Another program on the host's PC that says it is the friend.
	var liar: RefCounted = _load("online/joining.gd").new()
	var d := _wire(net, 4, FRIEND)
	liar.setup(_load, func(): return d)
	liar.window.want("eye")
	var run := func(seconds: float) -> void:
		for i in int(seconds / 0.05):
			there._process(0.05)
			mouth.tick(0.05)
			here._process(0.05)
			friend.tick(0.05)
			liar.tick(0.05)
			net.arrive()
	there.prepare({"seal": here.way.seal(), "start": {"seat": "boss", "others": ["mate"]}, "people": given, "me": str(HOST)})
	_is(battle.second.team_of.call(FRIEND) == 1 and battle.second.team_of.call(HOST) == 0 and battle.second.team_of.call(3) == -1, "everybody gets the side of their role, a stranger none")
	battle.second.window = true
	here.begin({}, null, box)
	here.start()
	friend.begin_window({})
	liar.begin_window({})
	run.call(2.0)
	_is(battle.begun == 0, "nothing is placed before the others are in")
	_is(told.any(func(m): return m.m == "loading" and m.part == "players"), "the host reads who is waited for: %s" % [told])
	_is(ears.battle.windows().size() == 1, "the friend's window isn't let in before the host's says that they are in the battle")
	battle.second.all_in = true
	people[str(FRIEND)]["in"] = true
	people[str(FRIEND)]["eye"] = {"why": "", "may": ["units", "messages"], "of_role": [], "can_ask": false}
	run.call(3.0)
	_is(battle.begun == 1 and told.any(func(m): return m.m == "ready"), "then it begins")
	_is(ears.battle.windows().size() == 2, "both windows are there: %s" % [ears.battle.windows()])
	_is(friend.window.state().open and not liar.window.state().open and people[str(FRIEND)].seal.length() == 64, "and whoever only says that they are the friend isn't")
	var mate: int = ears.battle.number_of(FRIEND)
	var who: Dictionary = ears.battle.windows().get(mate, {})
	_is(who.get("seat") == "mate" and who.get("side") == "blue" and who.get("name") == "Friend" and who.get("leader") == false, "with role and name: %s" % [who])
	# --- what is said goes to the host's window alone
	battle.told.emit({"m": "line", "to": "boss", "text": "secret"})
	battle.places = {"new": {"radius": 20.0}}          # put there from above
	battle.told.emit({"m": "look", "place": "new"})
	battle.ticked.emit(4.0)
	run.call(1.0)
	_is(told.any(func(m): return m.get("text") == "secret"), "the host's window hears the story")
	_is(told.any(func(m): return m.m == "look" and m.get("at") == [5.0, 7.0]), "what isn't in anybody's file comes along with it")
	_is(leaked.is_empty(), "the friend's window gets nothing of it: %s" % [leaked])
	_is(here.time > 0.0, "the clock comes over")
	# --- for somebody who comes later
	_is(box.picture().any(func(m): return m.m == "goal") and not told.any(func(m): return str(m.m).begins_with("match_")), "the picture is there, and no screen sees it")
	battle.told.emit({"m": "goal", "goal": "take", "state": "open"})
	run.call(0.2)
	_is(box.picture().any(func(m): return m.get("goal") == "take"), "with what was said since")
	battle.shows = [{"m": "goal", "goal": "take", "state": "done"}]
	run.call(2.5)
	_is(box.picture() == [{"m": "goal", "goal": "take", "state": "done"}], "until the next one: %s" % [box.picture()])
	# --- who leads what
	_is(box.not_theirs("mate") == {"men": [4, 5, 6, 90], "vehicles": [12]} and box.borrowed("mate") == {"guards": true}, "what the friend can't lead: %s" % [box.not_theirs("mate")])
	_is(box.not_theirs("boss").men.is_empty() and not "boss" in battle.asked, "the host's own is asked over there")
	# --- the friend can't do what only the host can
	var answers := []
	friend.window.ask("battle.hear", {"message": {"m": "begin"}}, func(x): answers.append(x))
	friend.window.ask("battle.people", {"people": {}}, func(x): answers.append(x))
	run.call(0.5)
	_is(answers.size() == 2 and answers.all(func(x): return x.get("ok") != true) and battle.heard.is_empty() and ears.battle.windows().size() == 2, "a friend's window can neither begin nor say who is in: %s" % [answers])
	here.hear({"m": "seat", "seat": "mate", "state": "player"})
	run.call(0.3)
	_is(battle.heard.any(func(m): return m.m == "seat"), "who came or went reaches the story")
	# --- rights
	var match_ = there.match_
	_is(match_.eye_rights(mate).may == ["units", "messages"] and match_.eye_rights().may == ["units"] and match_.eye_rights(99).may.is_empty(), "each has their own rights from above")
	people[str(FRIEND)]["eye"] = {"why": "The host has taken it back.", "may": [], "of_role": [], "can_ask": false}
	run.call(0.4)
	_is(match_.eye_rights(mate).why != "", "taken back counts within a moment")
	# --- calls
	_is(match_.others(300, 250).heavy and not match_.others(200, 250).heavy, "a large battle is called one")
	var asked := []
	box.called.connect(func(m): asked.append(m))
	_is(match_.take_call(7, "Friend").get("name") == "Friend" and match_.take_call(7).is_empty(), "a call is taken once")
	run.call(0.3)
	_is(asked.size() == 1 and asked[0].do == "take" and asked[0].by == "Friend", "and the window hears of it: %s" % [asked])
	# --- silence
	var line: Dictionary = net.bytes.duplicate()
	run.call(10.0)
	print("  bytes a second to the friend: %d, to the host's window: %d" % [(net.bytes[3] - line[3]) / 10.0, (net.bytes[2] - line[2]) / 10.0])
	box.list = func() -> Dictionary: return {}
	here.match_ = null
	run.call(6.0)
	_is(ears.battle.windows().size() == 1 and match_.eye_rights().may == ["units"], "an old list counts for nobody but the player at the window: %s" % [ears.battle.windows()])
	here.match_ = box
	box.list = func() -> Dictionary: return given.duplicate(true)
	for i in 30:
		run.call(1.0)
		if ears.battle.windows().size() == 2:
			print("  back after %d s" % (i + 1))
			break
	_is(ears.battle.windows().size() == 2 and ears.battle.number_of(FRIEND) == mate, "and they are back with the next one, by the same number")
	people.erase(str(FRIEND))
	run.call(0.5)
	_is(ears.battle.windows().size() == 1, "whoever leaves the lobby is out")
	_is(not liar.window.state().open, "the other program never got in")
	match_.take({"people": "nonsense"})
	match_.take({"people": {"x": 5, str(FRIEND): {"in": true, "eye": 3, "team": "a"}}})
	_is(match_.eye_rights(mate).may.is_empty(), "nonsense gives nobody anything")
	here.guest.free()
	for end in [ears, mouth, friend, liar]: end.let_go()
	for n in [battle, there, here]: n.free()
	net.ends.clear()
