extends SceneTree
# Tests of the way in and out of Gods Eye View, its one door for changes, and taking back. The battle here is made up.
#   godot --headless --no-header --path . --script dev/tests/gods_eye.gd

const HOME := "res://scenario_box/"

var bad := 0


class Field extends RefCounted:
	func is_open() -> bool: return true


class Battle extends Node:
	enum Is { IDLE, LOADING, READY, RUNNING, OVER, LEAVING }
	signal told(message)
	signal ticked(time)
	var is_ := Is.RUNNING
	var field := Field.new()
	var s := {"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "groups": {}, "seats": {"boss": {"side": "west", "name": "Boss"}}}
	var nudged := 0
	var mine := "boss"
	func own_seat() -> String: return mine
	func scenario() -> Dictionary: return s
	func is_adopted() -> bool: return false
	func engine(): return null
	func time() -> float: return 12.0
	func words(t) -> String: return str(t)
	func seat_is_taken(_n) -> bool: return true
	func nudge() -> void: nudged += 1
	func about(n) -> Dictionary: return {"side": s.groups[n].side, "men": 8, "vehicles": 0, "at": s.groups[n].at, "owner": "player"}


# Places, removes and moves in the made-up battle, and says how each is taken back.
class Units extends RefCounted:
	var mode
	func setup(m) -> void: mode = m
	func kinds() -> Array: return [{"id": "rifles"}]
	func limits() -> Dictionary: return {"men": [8, 400]}
	func about(_n) -> Dictionary: return {"hurt": 0}
	func take_over(_who: Array) -> Array: return []
	func ride_on(_rides: Array) -> void: pass
	func apart(_a: Dictionary) -> Array: return []
	func after_the_ride(_a: Dictionary): return null
	func told_for_later(_n: String) -> Array: return []
	func tick() -> void: pass
	func act_place(a: Dictionary) -> Dictionary:
		if a.at[0] > 900: return {"ok": false, "why": "Outside of the map."}
		var n: String = a.get("name", mode.new_name())
		mode.battle.s.groups[n] = {"side": a.side, "units": a.units, "at": a.at}
		return {"ok": true, "made": [n], "undo": [{"a": "remove", "who": [n]}], "text": "Placed"}
	func act_remove(a: Dictionary) -> Dictionary:
		var undo := []
		for n in a.who:
			var g = mode.battle.s.groups.get(n)
			if g == null: return {"ok": false, "why": "It's gone."}
			undo.append({"a": "place", "units": g.units, "side": g.side, "at": g.at, "name": n})
			mode.battle.s.groups.erase(n)
		return {"ok": true, "undo": undo, "text": "Removed"}
	func act_kill(_a) -> Dictionary: return {"ok": true, "undo": null, "text": "Killed"}


# Writes down what it hears.
class Notes extends RefCounted:
	var heard := []
	func did(a: Dictionary, answer: Dictionary, _time: float, _by := "") -> void:
		heard.append("%s%s %d" % [a.a, a.actions.size() if a.has("actions") else "", answer.get("made", []).size()])


# Leads the made-up groups, as far as `meanwhile` needs it.
class Leads extends RefCounted:
	var mode
	var ai := false
	var orders := {}
	func at_once(what: Callable): return what.call()
	func tick(_s) -> void: pass
	func about(_n) -> Dictionary: return {}
	func side(_s) -> Dictionary: return {"ai": ai}
	func act_side_ai(a) -> Dictionary:
		ai = a.on
		return {"ok": true, "undo": [{"a": "side_ai", "side": a.side, "on": not a.on}]}
	func act_order(a) -> Dictionary:
		var undo := []
		for n in a.who:
			undo.append({"a": "order", "who": [n], "do": orders.get(n, "stop")})
			orders[n] = a.do
		return {"ok": true, "undo": undo, "text": "Ordered"}


class Rights extends RefCounted:
	var on := true
	var may := ["units", "effects"]
	var alone := true
	func now() -> Dictionary: return {"on": on, "why": "Somebody said no.", "may": may, "alone": alone}


func _initialize() -> void:
	shapes()
	rights()
	await the_way()
	print("%d failed" % bad)
	quit(mini(bad, 1))


func shapes() -> void:
	var a: GDScript = load(HOME + "gods_eye/actions.gd")
	var good := {"a": "place", "units": ["rifles:8"], "side": "west", "at": [1, 2.5]}
	check(a.wrong(good) == "", "a good action is one")
	for x in [null, [], {}, {"a": 1}, {"a": "fly"}, {"a": "place"}, good.merged({"at": [1]}, true), good.merged({"at": [NAN, 1]}, true), good.merged({"at": ["1", 1]}, true),
			good.merged({"units": "rifles"}, true), good.merged({"units": [1]}, true), good.merged({"side": ""}, true), good.merged({"odd": 1}), good.merged({"owner": "me"}),
			{"a": "remove", "who": []}, {"a": "remove", "who": "x"}, {"a": "remove", "who": range(999).map(str)}, {"a": "do", "steps": [1]}, {"a": "do", "steps": []},
			{"a": "trigger", "event": {"x": Vector2.ONE}}, {"a": "trigger", "event": {1: 2}}, {"a": "trigger", "event": {"x": range(6000)}},
			{"a": "many", "actions": [good, {"a": "fly"}]}, {"a": "many", "actions": [{"a": "many", "actions": [good]}]}, {"a": "time", "paused": 1}, good.merged({"facing": 1e300})]:
		check(a.wrong(x) != "", "refused: " + str(x).left(70))
	var deep := {}
	for i in 60:
		deep = {"x": deep}
	check(a.wrong({"a": "trigger", "event": deep}) != "", "too deep is refused")
	check(a.rights_for({"a": "do", "steps": [{"explode": "x"}]}) == ["effects"], "a shell needs effects")
	check(a.rights_for({"a": "do", "steps": [{"if": {"chance": 5}, "then": [{"owner": "x", "to": "ai"}], "else": [{"card": "Hi"}]}]}) == ["control", "messages"], "steps inside of steps count")
	check(a.rights_for({"a": "do", "steps": [{"set": "x", "to": 1}]}) == ["triggers"], "everything else needs triggers")
	var trap := {"a": "trigger", "event": {"when": {"after": "0:10"}, "do": [{"if": {"chance": 5}, "then": [{"fire": "x"}, {"use": "fall_back"}]}, {"set": "x", "to": 1}]}}
	check(a.rights_for(trap) == ["triggers", "effects", "control"], "what a trigger does later needs the same as doing it now")
	check(a.rights_for({"a": "many", "actions": [trap]}) == ["triggers", "effects", "control"], "also among others")
	check(a.rights_for(trap, true) == ["triggers"], "but one that was there can come back")
	check(a.rights_for({"a": "trigger", "name": "x", "event": null}) == ["triggers"], "or be taken away")
	check(a.rights_for({"a": "many", "actions": [good, good, {"a": "say", "text": "x"}]}) == ["units", "messages"], "several need all of theirs")
	for n in a.LIST:
		check(a.LIST[n].part in ["", "units", "control", "story", "keep"] and (a.LIST[n].may == "" or a.LIST[n].may in a.RIGHTS), "the entry " + n)


class Others extends RefCounted:
	var playing := true
	var there := {"why": "", "can_ask": false, "may": ["units", "control", "triggers", "effects", "messages"]}
	func is_playing() -> bool: return playing
	func eye_rights(_who := 0) -> Dictionary: return there


class Skirmish extends RefCounted:
	var here := true
	var no := "Not everybody has agreed."
	func is_here() -> bool: return here
	func why() -> String: return no


class View extends Node:
	var away := false
	func hands_off(on: bool) -> void: away = on


class Mode extends RefCounted:
	var battle := Battle.new()
	var skirmish
	var desk
	var nobody_else := true
	var alone := func() -> bool: return nobody_else


# Whether it may be used, asked anew each time.
func rights() -> void:
	var r = load(HOME + "gods_eye/rights.gd").new()
	check(not r.now().on, "nothing without a battle")
	var mode := Mode.new()
	r.setup(mode)
	var s: Dictionary = mode.battle.s
	check(r.now().on and r.now().may == r.PARTS and r.now().alone and r.now().why == "", "alone all of it")
	s["gods_eye"] = ["messages", "units", "tanks"]
	check(r.now().may == ["units", "messages"], "or what the maker allows")
	s.seats["god"] = {"side": "", "name": "God", "gods_eye": ["messages"]}
	mode.battle.mine = "god"
	check(r.now().may == ["messages"], "whoever has such a role gets what stands in the role")
	s["gods_eye"] = "no"
	check(r.now().on and r.now().may == ["messages"], "also where the scenario gives the host nothing")
	mode.battle.mine = "boss"
	check(r.of_role(s, "boss").is_empty() and r.of_role(s, "nobody").is_empty(), "other roles have nothing of their own")
	s["gods_eye"] = "no"
	check(not r.now().on and r.now().may.is_empty() and r.now().why != "" and not r.now().can_ask, "or none of it")
	s.erase("gods_eye")
	mode.nobody_else = false
	check(not r.now().on and not r.now().alone, "with others only if somebody can say that they agreed")
	var others := Others.new()
	r.online = others
	check(r.now().on and not r.now().alone, "they did")
	others.there.may = ["units"]
	s["gods_eye"] = ["units", "effects"]
	check(r.now().may == ["units"], "only what both the maker and the players allow")
	s["gods_eye"] = ["effects"]
	check(not r.now().on, "which can be nothing")
	s.erase("gods_eye")
	others.there = {"why": "Not all agreed.", "can_ask": true, "may": []}
	check(not r.now().on and r.now().why == "Not all agreed." and r.now().can_ask, "somebody didn't, and can be asked")
	s["gods_eye"] = {"can": {"smoke": {"do": "smoke"}, "squads": {"do": "bring", "units": ["rifles"]}}}
	others.there = {"why": "", "can_ask": false, "may": r.PARTS, "seat": "a"}
	check(not r.now().on, "limits, without the file for them")
	r.limits = load(HOME + "gods_eye/limits.gd")
	check(not r.now().on and r.now().why != "", "or without anybody who counts")
	mode.desk = {"counting": self}
	check(r.now().on and r.now().may == ["units", "effects"] and r.now().seat == "a", "somebody counts: only the parts that they need")
	s["seats"] = {"a": {"gods_eye": "yes"}, "b": {"gods_eye": {"can": {"x": {"do": "say"}}}}}
	mode.desk = null
	check(r.now().on, "a role of its own without limits has none")
	r.online = null; mode.nobody_else = true; mode.battle.mine = "b"
	check(not r.now().on, "alone they count as well")
	mode.desk = {"counting": self}
	check(r.now().on and r.now().may == ["messages"] and r.now().seat == "b", "those of one's own role")
	s.erase("gods_eye"); s.erase("seats"); others.there = {"why": "Not all agreed.", "can_ask": true, "may": []}; r.online = others; mode.nobody_else = false; mode.battle.mine = ""
	mode.skirmish = Skirmish.new()
	check(not r.now().on and r.now().why == mode.skirmish.no and r.now().may.is_empty(), "a normal skirmish has its own answer")
	mode.skirmish.no = ""
	check(r.now().on and r.now().may == r.PARTS, "which can be yes")
	mode.skirmish.here = false
	check(not r.now().on, "and counts only there")
	mode.battle.free()


func the_way() -> void:
	var battle := Battle.new()
	root.add_child(battle)
	var m = load(HOME + "gods_eye/mode.gd").new()
	var heard := []
	m.told.connect(func(x): heard.append(x))
	root.add_child(m)
	await process_frame
	check(m.setup(func(path): return load(HOME + path) if path in ["gods_eye/actions.gd", "gods_eye/battle_desk.gd", "gods_eye/history.gd"] else null, battle, {}), "it starts without its other parts")
	m.off.clear()
	m.units = Units.new()
	m.units.setup(m)
	var rights := Rights.new()
	m.rights = rights
	var squad := {"a": "place", "units": ["rifles"], "side": "west", "at": [0, 0]}
	check(not m.act(squad).ok and battle.s.groups.is_empty(), "nothing changes while it's closed")
	battle.is_ = Battle.Is.READY
	m.toggle()
	check(not m.is_open() and heard.back().m == "refused", "not before the battle, and it says so")
	battle.is_ = Battle.Is.RUNNING
	rights.on = false
	check(m.open() == "Somebody said no.", "not without the right")
	rights.on = true
	m.toggle()
	check(m.is_open() and heard.any(func(x): return x.m == "opened") and heard.back().m == "picture", "in, with a picture")
	check(not m.used, "only looking isn't using")
	var done: Dictionary = m.act(squad)
	var n: String = done.made[0]
	check(done.ok and battle.s.groups.has(n) and battle.nudged == 1 and m.used, "a squad is placed at once")
	check(not m.act({"a": "say", "text": "x"}).ok, "what isn't allowed stays undone")
	check(not m.act({"a": "order", "who": [n], "do": "move", "at": [1, 1]}).ok, "and so does what has no part")
	check(m.picture().groups[n].by_host and m.picture().sides.west.men == 8 and m.picture().undo == "Placed", "the picture has it")
	check(JSON.parse_string(JSON.stringify(m.picture())) != null, "the picture is plain data")
	check(m.undo().ok and battle.s.groups.is_empty(), "taken back")
	check(not m.undo().ok, "nothing more to take back")
	check(m.redo().ok and battle.s.groups.keys() == [n], "done again, under the same name")
	check(m.undo().ok and m.redo().ok and m.undo().ok and battle.s.groups.is_empty(), "back and forth")
	m.act(squad)
	check(not m.redo().ok, "something new ends the way forth")
	m.act({"a": "kill", "who": ["x"]})
	check(m.undo().ok and battle.s.groups.is_empty(), "what can't be taken back doesn't stand in the way")
	done = m.act({"a": "many", "text": "Three", "actions": [squad, squad, squad]})
	check(done.ok and done.made.size() == 3 and battle.s.groups.size() == 3 and m.undo().ok and battle.s.groups.is_empty(), "several are one step")
	done = m.act({"a": "many", "actions": [squad, squad.merged({"at": [999, 0]}, true), squad]})
	check(not done.ok and done.why == "Outside of the map." and battle.s.groups.size() == 1 and m.undo().ok and battle.s.groups.is_empty(), "what came before a failure can be taken back")
	m.keep = Notes.new()
	m.act(squad)
	m.act({"a": "many", "actions": [squad, squad]})
	m.act({"a": "many", "actions": [squad, squad.merged({"at": [999, 0]}, true), squad]})
	m.act(squad.merged({"at": [999, 0]}, true))
	m.undo()
	m.redo()
	for i in 3:
		m.undo()
	check(m.keep.heard == ["place 1", "many2 2", "many1 1", "undo 0", "redo 1", "undo 0", "undo 0", "undo 0"] and battle.s.groups.is_empty(), "the diary hears each step once: %s" % [m.keep.heard])
	m.keep = null
	n = m.act(squad).made[0]
	battle.s.groups.erase(n)
	check(not m.undo().ok and m.picture().undo == "", "what the battle took can't be taken back, and doesn't block the rest")
	rights.may = []
	check(not m.act(squad).ok and battle.s.groups.is_empty(), "a right that ended counts at once")
	rights.may = ["units"]
	m.act(squad)
	rights.may = []
	check(not m.undo().ok and battle.s.groups.size() == 1, "also for taking back")
	rights.may = ["units"]
	check(m.act({"a": "time", "paused": true}).ok and paused, "alone it can be paused")
	check(m.act(squad).ok, "and changed meanwhile")
	m.close()
	check(not m.is_open() and not paused, "out, and time goes on")
	rights.alone = false
	m.open()
	check(not m.act({"a": "time", "paused": true}).ok and not paused, "with others there is no pause")
	rights.on = false
	m._process(5.0)
	check(not m.is_open() and heard.back().m == "closed" and heard.back().why == "Somebody said no.", "without the right it closes by itself")
	rights.on = true
	m.open()
	battle.told.emit({"m": "end"})
	check(not m.is_open(), "it closes with the battle")
	m.view = View.new()
	m.beside(true)
	m.view.hands_off(true)
	m.close()
	check(not m.view.away, "the end gives the game its keys back, also from the map's own window")
	m.view.free()
	m.view = null
	var control := Leads.new()
	m.control = control
	m.own_side = func(): return "west"
	rights.may = ["units", "control"]
	m.meanwhile = "ai"
	check(m.beside(true) == "" and m.is_open() and not m.is_inside() and m.control.ai == false, "the map in its own window: the host goes on leading")
	check(m.act({"a": "place", "side": "west", "units": ["rifles"], "at": [0, 0]}).ok, "and changes work")
	check(m.picture().window and not m.picture().inside, "the screen hears which it is")
	m.toggle()
	check(m.is_inside(), "the key leads in")
	m.toggle()
	check(m.is_open() and not m.is_inside(), "and out, the window stays")
	m.beside(false)
	check(not m.is_open() and heard.back().m == "closed", "without the window that's the end")
	m.open()
	check(control.ai, "the AI leads the own team meanwhile")
	m.hear({"m": "meanwhile", "how": "go_on"})
	check(not control.ai, "and no longer")
	battle.s.groups = {"a": {"side": "west", "units": [], "at": [0, 0]}, "b": {"side": "west", "units": [], "at": [0, 0]}, "c": {"side": "east", "units": [], "at": [0, 0]}}
	control.orders = {"a": "move", "b": "attack", "c": "move"}
	m.hear({"m": "meanwhile", "how": "hold"})
	check(control.orders == {"a": "stop", "b": "stop", "c": "move"}, "the own team stands")
	m.act({"a": "order", "who": ["b"], "do": "hold"})
	m.close()
	check(control.orders == {"a": "move", "b": "hold", "c": "move"}, "and goes on, but what the host ordered stays")
	battle.told.emit({"m": "ready"})
	m.open()
	check(not m.used and not m.undo().ok, "a new battle begins without the old steps")
	m.open()
	m.let_go()
	check(not m.is_open() and not m.is_processing(), "gone when the mod is taken out")


func check(good: bool, what: String) -> void:
	if not good:
		bad += 1
	print(("ok    " if good else "FAIL  ") + what)
