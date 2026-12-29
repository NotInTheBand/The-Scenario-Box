extends SceneTree
# Gods Eye View with several people at once: gods_eye/battle_desk.gd with the real mode, actions and history, in a made-up battle.
# Everything that a window asks goes through JSON, as it does over a line.
#   godot --headless --no-header --path . --script dev/tests/gods_eye_desk.gd

const HOME := "res://scenario_box/"
const REAL := ["gods_eye/actions.gd", "gods_eye/battle_desk.gd", "gods_eye/history.gd", "gods_eye/keep.gd", "gods_eye/gate.gd", "send/parcel.gd"]
const EVERYTHING := ["units", "control", "triggers", "effects", "messages"]

var bad := 0
var battle: Battle
var m                                  # gods_eye/mode.gd
var d                                  # its desk
var rights: Rights
var units: Units
var control: Leads
var heard := []                        # what the window at the battle hears
var told := []                         # [who, message]
var poor := false                      # purses are never empty, unless a test wants that


class Field extends RefCounted:
	func inside(at: Vector3) -> Vector3: return Vector3(clampf(at.x, -988, 988), at.y, clampf(at.z, -988, 988))
	func is_open() -> bool: return true


class Battle extends Node:
	enum Is { IDLE, LOADING, READY, RUNNING, OVER, LEAVING }
	signal told(message)
	signal ticked(time)
	var is_ := Is.RUNNING
	var field := Field.new()
	var s := {}
	var _start := {"seat": "boss"}
	var now := 10.0
	func scenario() -> Dictionary: return s
	func is_adopted() -> bool: return false
	func engine(): return null
	func time() -> float: return now
	func words(t) -> String: return str(t)
	func seat_is_taken(_n) -> bool: return true
	func nudge() -> void: pass
	func about(n) -> Dictionary: return {"side": s.groups[n].side, "men": 8, "vehicles": 0, "at": s.groups[n].at, "owner": "player"}
	func go_on(seconds: float) -> void:
		now += seconds
		ticked.emit(now)


class Units extends RefCounted:
	var mode
	var full := false
	func setup(x) -> void: mode = x
	func kinds() -> Array: return []
	func limits() -> Dictionary: return {}
	func about(_n) -> Dictionary: return {}
	func fits(_units, _side, at) -> Dictionary: return {"ok": true, "at": at}
	func idle() -> Dictionary: return {"who": []}
	func take_over(_who: Array) -> Array: return []
	func ride_on(_rides: Array) -> void: pass
	func apart(_a: Dictionary) -> Array: return []
	func after_the_ride(_a: Dictionary): return null
	func tick() -> void: pass
	func act_place(a: Dictionary) -> Dictionary:
		if full: return {"ok": false, "why": "There is no room here.", "later": true}
		var n: String = a.get("name", mode.new_name())
		mode.battle.s.groups[n] = {"side": a.side, "units": a.units, "at": a.at, "do": a.get("was", {}).get("do", "stop")}
		return {"ok": true, "made": [n], "undo": [{"a": "remove", "who": [n]}], "text": "Placed"}
	func act_remove(a: Dictionary) -> Dictionary:
		var undo := []
		for n in a.who:
			var g = mode.battle.s.groups.get(n)
			if g == null: return {"ok": false, "why": "It's gone."}
			undo.append({"a": "place", "units": g.units, "side": g.side, "at": g.at, "name": n, "was": {"do": g["do"]}})
			mode.battle.s.groups.erase(n)
		return {"ok": true, "undo": undo, "text": "Removed"}


class Leads extends RefCounted:
	var mode
	var who_held := []
	var given := []
	var by := []
	func at_once(what: Callable): return what.call()
	func tick(_s) -> void: pass
	func about(_n) -> Dictionary: return {}
	func side(_s) -> Dictionary: return {"ai": false}
	func holders() -> Array: return who_held
	func hand_over(from: int, to: int) -> void:
		who_held[who_held.find(from)] = to
	func give_back_from(who: int) -> void:
		given.append(who)
		who_held.erase(who)
	func act_order(a: Dictionary) -> Dictionary:
		var undo := []
		for n in a.who:
			var g = mode.battle.s.groups.get(n)
			if g == null: return {"ok": false, "why": "It's gone."}
			undo.append({"a": "order", "who": [n], "do": g["do"]})
			g["do"] = a.do
		by.append(mode.desk.acting)
		return {"ok": true, "undo": undo, "text": "Ordered"}


# The real one has this question in the lobby's branch.
class Rights extends RefCounted:
	var of := {0: EVERYTHING}
	func now(who := 0) -> Dictionary:
		return {"on": of.has(who), "why": "" if of.has(who) else "The host has given it to somebody else.", "may": of.get(who, []), "alone": false}


func _initialize() -> void:
	for x in get_method_list():
		if x.name.begins_with("test_"):
			await begin()
			call(x.name)
			m.free()
			battle.free()
	print("%d failed" % bad)
	quit(mini(bad, 1))


func check(good: bool, what: String) -> void:
	if not good:
		bad += 1
	print(("ok    " if good else "FAIL  ") + what)


func _a_battle() -> Battle:
	return Battle.new()


func begin() -> void:
	battle = _a_battle()
	battle.s = {"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "groups": {"alpha": {"side": "west", "units": [], "at": [0, 0], "do": "stop"}},
		"seats": {"boss": {"side": "west", "name": "Boss"}, "second": {"side": "east", "name": "Second"}, "god": {"name": "God"}}, "events": {"dawn": {}}}
	root.add_child(battle)
	m = load(HOME + "gods_eye/mode.gd").new()
	root.add_child(m)
	await process_frame
	m.setup(func(path): return load(HOME + path) if path in REAL else null, battle, {})
	m.off.clear()
	units = Units.new()
	units.setup(m)
	m.units = units
	control = Leads.new()
	control.mode = m
	m.control = control
	rights = Rights.new()
	m.rights = rights
	d = m.desk
	d.name_of = func(who: int) -> String: return ["Host", "Ann", "Ben", "Cem", "Dee"][who]
	d.seat_of_person = func(who: int) -> String: return ["boss", "second", "god", "", ""][who]
	heard = []
	told = []
	m.told.connect(func(x): heard.append(x))
	d.told.connect(func(who, x): told.append([who, x]))
	for who in 5:
		rights.of[who] = EVERYTHING
	m.open()
	for who in [1, 2, 3, 4]:
		check(ask(who, "in").ok, "in: %d" % who)


func ask(who: int, what: String, with := {}) -> Dictionary:
	if not poor: d.gate.begin()
	var got: Dictionary = d.hear(who, what, JSON.parse_string(JSON.stringify(with)))
	var plain = JSON.parse_string(JSON.stringify(got))
	check(plain != null and got.has("ok") and (got.ok or got.why != "" and got.code != ""), "an answer to %s" % what) if plain == null or not got.has("ok") or not got.ok and (got.why == "" or not got.has("code")) else null
	check(not got.has("undo") and not got.has("ended"), "nothing of undo leaves the battle") if got.has("undo") or got.has("ended") else null
	return got


func act(who: int, action: Dictionary) -> Dictionary:
	return ask(who, "act", {"action": action})


func order(n: String, how: String) -> Dictionary:
	return {"a": "order", "who": [n], "do": how}


const SQUAD := {"a": "place", "units": ["rifles"], "side": "west", "at": [1, 1]}


# What the Lead asked of the first round.
func test_one_friend_one_squad() -> void:
	var n: String = act(1, SQUAD).made[0]
	check(act(1, order(n, "move")).ok and battle.s.groups[n]["do"] == "move", "placed and sent")
	var mine: Dictionary = act(0, SQUAD)
	var no := act(1, {"a": "order", "who": ["nobody"], "do": "move"})
	check(not no.ok and no.code == "no" and no.why == "It's gone.", "a refusal in words")
	check(ask(1, "undo").ok and ask(1, "undo").ok and not battle.s.groups.has(n), "and taken back")
	check(battle.s.groups.has(mine.made[0]) and m.undo().ok and not battle.s.groups.has(mine.made[0]), "the host's own is left alone, and taken back by the host")
	check(ask(1, "undo").code == "gone" and ask(1, "redo").ok and battle.s.groups.has(n), "nothing more, and done again")
	check(control.by == [1, 1], "whoever gave the order is known while it is done: %s" % [control.by])
	var log_: Array = d.log.map(func(x): return x.text)
	check("Ann: Placed" in log_ and "Placed" in log_, "the log has names: %s" % [log_])


func test_the_same_thing() -> void:
	act(1, order("alpha", "move"))
	act(2, order("alpha", "hold"))
	var no := ask(1, "undo")
	check(not no.ok and no.has("step") and no.since[0].who == 2 and no.why.contains("Ben") and battle.s.groups.alpha["do"] == "hold", "she is asked: %s" % no.why)
	check(ask(1, "undo", {"step": no.step}).ok == false, "the number alone isn't a yes")
	check(ask(1, "undo", {"step": no.step, "anyway": true}).ok and battle.s.groups.alpha["do"] == "stop", "with a yes it is done")
	check(not ask(2, "undo").ok and ask(2, "undo").ok and battle.s.groups.alpha["do"] == "move", "the second press alone is a yes, too")
	# Something else in between, and it asks anew.
	battle.told.emit({"m": "ready"})
	m.open()
	ask(1, "in")
	ask(2, "in")
	act(1, order("alpha", "a"))
	act(2, order("alpha", "b"))
	ask(1, "undo")
	act(1, SQUAD)
	ask(1, "undo")
	check(not ask(1, "undo").ok, "after something else she is asked again")
	check(ask(1, "undo", {"step": 999}).code == "gone", "a step that isn't the last one any more")


func test_the_leader_takes_back() -> void:
	act(1, order("alpha", "a"))
	var step: int = d.steps_of(1).undo_step
	act(2, SQUAD)
	check(ask(2, "take_back", {"step": step}).code == "not_yours", "only the leader may do that")
	check(ask(0, "take_back", {"step": step}).ok and battle.s.groups.alpha["do"] == "stop", "any step, also not the last one")
	check(ask(0, "take_back", {"step": step}).code == "gone", "once")
	check(d.steps_of(1).undo == "" and d.steps_of(1).redo == "Ordered" and d.steps_of(0).undo == "", "she can do it again, and it isn't a step of the host")
	act(1, order("alpha", "a"))
	act(2, order("alpha", "b"))
	step = d.steps_of(1).undo_step
	check(not ask(0, "take_back", {"step": step}).ok and ask(0, "take_back", {"step": step, "anyway": true}).ok, "the leader is asked, too")
	check(ask(0, "take_back", {"step": "x"}).code == "gone" and ask(0, "take_back", {"step": 1e300}).code == "gone", "whatever is sent as a number")


func test_losing_it() -> void:
	act(1, order("alpha", "a"))
	control.who_held = [0, 1, 2]
	rights.of.erase(1)
	var no := act(1, SQUAD)
	check(no.code == "not_yours" and no.why.contains("somebody else") and battle.s.groups.size() == 1, "at once")
	check(told.size() == 1 and told[0][0] == 1 and told[0][1].m == "closed" and not d.is_in(1), "and her window closes")
	check(ask(1, "undo").code == "not_yours" and ask(1, "in").code == "not_yours", "no undo, no way in")
	battle.go_on(1.1)
	battle.go_on(1.1)
	check(control.given.is_empty(), "not after a look or two")
	battle.go_on(1.1)
	check(control.given == [1], "then what she led goes back, and only that: %s" % [control.given])
	rights.of[1] = EVERYTHING
	check(ask(1, "in").ok and ask(1, "undo").ok and battle.s.groups.alpha["do"] == "stop", "whoever gets it back has the steps from before")
	d.lost(2, "Ben has left.")
	check(control.given == [1, 2] and not d.is_in(2), "for good: at once")
	rights.of[3] = ["units"]
	check(act(3, order("alpha", "a")).code == "not_yours" and act(3, SQUAD).ok and d.is_in(3), "only a part of it")
	act(4, order("alpha", "x"))
	rights.of[4] = ["units"]
	check(ask(4, "undo").code == "not_yours" and battle.s.groups.alpha["do"] == "x", "a right that ended counts for taking back, too")


# Whoever only dropped out finds what they led as they left it, for as long as `waits` says so.
func test_dropping_out() -> void:
	act(1, order("alpha", "a"))
	control.who_held = [1, 2]
	var away := [1, 2]
	d.waits = func(who: int) -> bool: return who in away
	rights.of.erase(1)
	rights.of.erase(2)
	for i in 8:
		battle.go_on(1.1)
	check(control.given.is_empty() and not d.is_in(1) and act(1, SQUAD).code == "not_yours", "nothing goes back, and they can do nothing meanwhile")
	rights.of[1] = EVERYTHING
	away.erase(1)
	for i in 4:
		battle.go_on(1.1)
	check(control.given.is_empty() and ask(1, "in").ok, "back again: still theirs")
	away.clear()
	d.lost(2, "Ben has left.")
	check(control.given == [2], "not back in time: it goes back")
	control.given.clear()
	control.who_held = [1]
	rights.of.erase(1)
	battle.go_on(1.1)
	battle.go_on(1.1)
	check(control.given.is_empty(), "the looks count from the beginning")
	battle.go_on(1.1)
	check(control.given == [1], "nobody waits for a right that was taken away")


# What somebody led when the battle was saved waits for whoever has their seat now.
func test_after_loading() -> void:
	d.begin()
	var second: int = d.whoever_has("second")
	var god: int = d.whoever_has("god")
	control.who_held = [second, god]
	check(d.whoever_has("second") == second and second != god and d.seat_of(god) == "god", "one number for each seat")
	rights.of[2] = ["units"]
	d.may({"who": 2, "seat": "god"})
	battle.go_on(1.1)
	check(control.who_held == [second, god], "nobody is there yet who may lead them")
	d.may({"who": 1, "seat": "second"})
	battle.go_on(1.1)
	check(control.who_held == [1, god] and control.given.is_empty(), "the one with that seat has them: %s" % [control.who_held])
	for i in 12:
		battle.go_on(1.1)
	check(control.given.is_empty(), "the other one is waited for")
	battle.go_on(1.1)
	check(control.given == [god], "then it goes back: %s" % [control.given])
	var mine: int = d.whoever_has("boss")
	control.who_held = [mine]
	battle.go_on(1.1)
	check(control.who_held == [0], "the host can have that seat now, too")


# What the screens need around it: calls for help, who changed something, and the way back up.
func test_around_it() -> void:
	var calls := {7: {"who": 7, "name": "Cleo", "at": [5.0, 6.0]}}
	var by := []
	m.others = func(_units: int) -> Dictionary: return {"here": 3, "calls": calls.values(), "muted": [{"who": 9, "name": "Loud"}]}
	m.take_call = func(who: int, name_: String) -> Dictionary:
		by.append(name_)
		var one: Dictionary = calls.get(who, {})
		calls.erase(who)
		return one
	var others: Dictionary = m.picture(true, 1).others
	check(others.calls.size() == 1 and not others.has("muted") and m.picture().others.has("muted"), "everybody up there sees the calls, only the host whom they don't hear")
	var got := ask(1, "call_go", {"who": 7.0})
	check(got.ok and got.at == [5.0, 6.0] and by == ["Ann"], "she looks after it, under her name: %s" % [by])
	check(ask(2, "call_go", {"who": 7}).code == "gone" and ask(2, "call_go", {"who": "x"}).code == "wrong", "the next one is too late")
	check(d.changed_by.is_empty(), "nobody has changed anything yet")
	act(1, SQUAD)
	act(0, SQUAD)
	act(2, {"a": "nonsense"})
	check(d.changed_by.keys() == [1, 0], "who has changed something: %s" % [d.changed_by])
	d.begin()
	check(d.changed_by.is_empty(), "a new battle, nobody")
	for at in [[99999, 0], [0, -1010]]:
		var no := act(1, SQUAD.merged({"at": at}, true))
		check(not no.ok and no.why.contains("outside"), "outside of the map: %s" % [no.why])
	check(not act(1, {"a": "many", "actions": [SQUAD, SQUAD.merged({"at": [5000, 0]}, true)]}).ok and act(1, SQUAD.merged({"at": [998, -998]}, true)).ok, "also among several, but not at the edge")
	check(act(0, SQUAD.merged({"at": [5000, 0]}, true)).ok, "the host as before")
	var closed := []
	m.told.connect(func(x): if x.m == "closed": closed.append(x))
	m.own_side = func() -> String: return ""
	m.leave(true)
	m.open()
	m.close("It's over.")
	m.own_side = func() -> String: return "west"
	m.open()
	m.leave(true)
	check(closed.map(func(x): return x.get("watch", false)) == [true, false, false], "a host without a team hears how to come back, if they left by themselves: %s" % [closed])


# The host gives it away and has none themselves.
func test_without_the_host() -> void:
	m.close()
	check(m.is_processing() and d.anyone() and act(1, SQUAD).ok, "it goes on for the others")
	rights.of.erase(0)
	check(m.open() != "" and act(1, SQUAD).ok, "also if the host can't open it")
	control.who_held = [1]
	for i in 5:
		battle.go_on(1.1)
	check(control.given.is_empty() and d.is_in(1), "nothing of hers goes back")
	for who in [1, 2, 3, 4]:
		ask(who, "out")
	check(not d.anyone() and not m.is_processing() and act(1, SQUAD).code == "not_yours", "and ends with the last one")
	ask(1, "in")
	battle.told.emit({"m": "end"})
	check(not d.anyone() and told.back()[1].why == "The battle is over.", "or with the battle")
	battle.is_ = Battle.Is.OVER
	check(ask(1, "in").code == "over", "nobody comes in afterwards")


func test_what_nobody_may_send() -> void:
	var before := str(battle.s)
	for x in [null, 1, "x", [], {}, {"a": "fly"}, SQUAD.merged({"at": [1e300, 0]}, true), SQUAD.merged({"name": "alpha"}), SQUAD.merged({"was": {}}), {"a": "put", "who": ["alpha"], "at": [1, 1], "back": {}},
			{"a": "split", "who": ["alpha"], "name": "x"}, {"a": "own", "who": ["alpha"], "owner": "ai", "order": {}}, {"a": "arrive", "units": ["rifles"], "side": "west", "at": [1, 1], "gone": ["alpha"]},
			{"a": "board", "who": ["alpha"], "vehicle": "x", "again": true}, {"a": "unqueue", "who": ["alpha"], "behind": 0, "back": {}}, {"a": "person", "who": ["#1"], "name": "x", "person": "y"},
			{"a": "keep", "how": "start"}, {"a": "time", "paused": true}, {"a": "many", "actions": [SQUAD, SQUAD.merged({"name": "alpha"})]}, {"a": "many", "actions": [SQUAD, {"a": "time", "paused": true}]},
			{"a": "trigger", "name": "mine", "event": {}}, {"a": "goal", "name": "mine", "goal": {}}, {"a": "do", "steps": [{"card": "x"}], "with": {"places": {"mill": {}}}}]:
		var got := ask(1, "act", {"action": x})
		check(not got.ok and got.code in ["wrong", "not_yours"], "refused: %s" % str(x).left(80))
	check(ask(1, "act").code == "wrong" and ask(1, "commander").code == "no_door" and ask(1, "").code == "no_door", "nor without an action, nor anything else")
	check(str(battle.s) == before and d.steps_of(1).undo == "", "and nothing has changed")
	check(ask(1, "fits", {"units": ["rifles"], "side": "west", "at": [1, 1]}).fits.ok and ask(1, "fits", {"units": 3, "side": [], "at": "x"}).code == "wrong" and ask(1, "fits", {"units": ["rifles"], "side": "north", "at": [1, 1]}).code == "wrong", "whether it fits")
	check(ask(1, "why_not", {"event": 3}).code == "gone", "a trigger that isn't there")


# "@7" is the same man on every computer, "#..." only at the battle.
func test_single_men() -> void:
	var man := Node.new()
	d.by_number = func(n: int): return man if n == 7 else null
	m.units = One.new()
	var got: Dictionary = d._taken_in({"a": "turn", "who": ["@7", "alpha", "@8", "@x"], "facing": 90})
	check(got.who == ["#412", "alpha", "#0", "#0"], "numbers become the battle's own: %s" % [got.who])
	got = d._taken_in({"a": "say", "text": "@7 is here", "to": "@7"})
	check(got.text == "@7 is here", "but not in a text")
	m.units = null
	man.free()


class One extends RefCounted:
	class Hand:
		func number(_u) -> String: return "#412"
	var hand := Hand.new()


func test_the_picture() -> void:
	act(1, SQUAD)
	act(2, order("alpha", "x"))
	var hers: Dictionary = m.picture(true, 1)
	var his: Dictionary = m.picture(true, 2)
	check(hers.undo == "Placed" and his.undo == "Ordered" and m.picture().undo == "", "everybody reads their own step")
	check(hers.own_side == "east" and his.own_side == "", "and sees their own side")
	check(hers.groups == his.groups and hers.log == m.picture().log and hers.log.size() == 2, "the rest is the same for all")
	check(not hers.has("commander") and hers.others == {} and JSON.parse_string(JSON.stringify(hers)) != null, "what is the host's stays there")


# Whoever asks for too much waits, and the others don't.
func test_the_purse() -> void:
	poor = true
	d.gate.took({"who": 1}, 5.0)
	check(act(1, SQUAD).code == "busy" and ask(1, "undo").code == "busy" and act(2, SQUAD).ok and m.act(SQUAD).ok, "only for her")
	check(ask(1, "out").ok and ask(1, "in").ok, "in and out always")
	for i in 30: battle.go_on(1.0)
	check(act(1, SQUAD).ok, "it fills again with the time of the battle")
	poor = false


func test_the_end() -> void:
	var end := {"a": "do", "steps": [{"end": "won"}]}
	check(act(1, end).code == "not_yours", "somebody who plays can't end the battle")


# As the way between windows and battle calls it.
func test_the_door() -> void:
	d = load(HOME + REAL[1]).new()
	d.setup(m, load(HOME + REAL[0]), load(HOME + REAL[2]).new())
	m.desk = d
	d.hear(1, "in", {})
	d.hear(2, "in", {})
	var ann := {"who": 1, "seat": "second", "side": "east", "name": "Ann", "leader": false, "own": false}
	check(d.door(ann, "eye.act", {"action": SQUAD}, {}).ok and d.may(ann), "a squad through the door")
	check(d.log.back().text == "Ann: Placed" and d.mine(ann).steps.undo == "Placed" and d.mine(ann).rights.side == "east", "with her name, and on her own board")
	check(d.board(ann).undo == "Placed" and d.door(ann, "eye.take_back", {"step": 1}, {}).code == "not_yours", "the picture is hers, and she isn't the leader")
	check(d.door({"who": 2, "name": "Ben", "seat": "", "leader": true}, "eye.take_back", {"step": 1.0}, {}).ok, "a leader who sits at another window")


# Room for everybody again only in a moment.
func test_a_moment_later() -> void:
	act(1, SQUAD)
	var n: String = battle.s.groups.keys().back()
	act(1, {"a": "remove", "who": [n]})
	units.full = true
	check(not ask(1, "undo").ok and d.steps_of(1).undo == "Removed", "no room, so it stays there")
	units.full = false
	check(ask(1, "undo").ok and battle.s.groups.has(n), "and works once there is")
	act(1, {"a": "remove", "who": [n]})
	units.full = true
	ask(1, "undo")
	check(ask(1, "undo").code == "gone" and d.steps_of(1).undo == "Placed", "twice in vain, and it no longer stands in the way")


# The helper of the host keeps steps of its own, as before.
func test_the_ai_program() -> void:
	var got: Dictionary = m.act(order("alpha", "x"), "AI commander")
	check(got.ok and got.undo.size() == 1 and d.steps_of(0).undo == "" and control.by == ["AI commander"], "it gets what takes it back, and the host's undo passes over it")
	check(m.take_back(got.undo, "Ordered", order("alpha", "x")).ok and battle.s.groups.alpha["do"] == "stop", "and takes it back")
	check(d.log[0].text == "AI commander: Ordered", "with its name in the log")


# Four people at random. Whoever takes everything back, one after the other and with a yes, leaves the battle as it was.
func test_at_random() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var asked := 0
	for i in 1500:
		var who := dice.randi_range(0, 4)
		var names: Array = battle.s.groups.keys()
		match dice.randi_range(0, 5):
			0 when names.size() < 12:
				act(who, SQUAD)
			1, 2 when not names.is_empty():
				act(who, order(names[dice.randi_range(0, names.size() - 1)], ["a", "b", "c"][i % 3]))
			3 when names.size() > 3:
				act(who, {"a": "remove", "who": [names[dice.randi_range(0, names.size() - 1)]]})
			4:
				var got := ask(who, "undo")
				asked += 1 if got.has("since") else 0
			5:
				ask(who, "redo")
	check(asked > 20 and not d.is_busy() and m.picture().groups.size() == battle.s.groups.size(), "1500 changes by five, asked %d times" % asked)
	for who in 5:
		for i in 1500:
			if ask(who, "undo").get("code", "") == "gone" and d.steps_of(who).undo == "":
				break
	check(range(5).all(func(who): return d.steps_of(who).undo == ""), "everything can be taken back in the end")
