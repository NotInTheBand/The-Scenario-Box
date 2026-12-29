extends "res://dev/tests/gods_eye_desk.gd"
# Limits in a running battle: gods_eye/counting.gd with the real desk, history and limits.gd, in the made-up battle of gods_eye_desk.gd.
#   godot --headless --no-header --path . --script dev/tests/gods_eye_limits.gd

const LIMITS := {
	"resources": {"infantry": {"name": "Infantry"}, "supplies": {"name": "Supplies", "each_minute": 30}},
	"can": {
		"squads": {"do": "bring", "units": ["rifles"], "side": "west", "costs": {"infantry": 1}, "for_each": "man", "places": ["wall", "farm"], "enemy_at_least": 30, "led_by": {"wall": "me", "farm": "boss"}},
		"tanks": {"do": "bring", "units": ["tank"], "side": "west", "costs": {"supplies": 40}, "most": 2, "rest": "1:00"},
		"smoke": {"do": "smoke", "for": "0:25", "most": 2, "rest": "1:00"},
		"lead": {"do": "order"},
		"well": {"do": "heal", "costs": {"supplies": 1}},
	},
}

var engine: Engine_
var men: Men


class Engine_ extends RefCounted:
	var v := {"infantry": 24, "supplies": 50.0}
	var most := {"infantry": 60, "supplies": 100}
	func value(n): return v.get(n)
	func live_do(steps: Array) -> String:
		for step in steps: v[step.add] = clampf(v[step.add] + step.by, 0, most[step.add])
		return ""


class Field2 extends Field:
	func is_man(u) -> bool: return u.man
	func average(units: Array) -> Vector3: return units[0].at


class Battle2 extends Battle:
	var e
	func engine(): return e
	func seat_of(n) -> String: return s.groups[n].get("seat", "")
	func about(n) -> Dictionary: return super(n).merged({"owner": s.groups[n].get("owner", "player")}, true)
	func place_at(n) -> Vector3: return Vector3(s.places[n].at[0], 0, s.places[n].at[1])
	func is_at(n: String, spot: Vector2) -> bool: return spot.distance_to(Vector2(s.places[n].at[0], s.places[n].at[1])) <= s.places[n].radius


class One extends RefCounted:
	var man := true
	var at := Vector3.ZERO
	var state := [1.0, 100]


class Hand extends RefCounted:
	func newest(n: String) -> String: return n


class Men extends Units:
	var of := {}                # group -> [One]
	var hand := Hand.new()
	var enemy := Vector3(500, 0, 0)
	func count(units: Array) -> Dictionary:
		var out := {"men": 0, "vehicles": 0}
		for u in units: out["vehicles" if u.begins_with("tank") else "men"] += 1 if u.begins_with("tank") else 8
		return out
	func things(who: Array) -> Array:
		var out := []
		for n in who:
			if not n.begins_with("#"): out.append_array(of.get(n, []))
			elif is_instance_id_valid(int(n.substr(1))): out.append(instance_from_id(int(n.substr(1))))
		return out
	func numbers_now() -> Dictionary: return {}
	func marks(who: Array, _hulls: bool) -> Dictionary:
		var out := {}
		for u in things(who): out["#%d" % u.get_instance_id()] = u.state.duplicate()
		return out
	func enemy_within(_side, at: Vector3, metres: float) -> bool: return at.distance_to(enemy) < metres
	func act_place(a: Dictionary) -> Dictionary:
		var done := super(a)
		if done.ok:
			var n: String = done.made[0]
			if a.has("players"): mode.battle.s.groups[n].merge({"owner": a.owner, "seat": a.get("seat", ""), "players": a.players})
			of[n] = range(count(a.units).men).map(func(_i): return One.new())
		return done
	var missing := {"men": 7, "vehicles": 0}
	var room := 100
	func lost(_who: Array) -> Dictionary: return missing.duplicate()
	func act_refill(_a: Dictionary) -> Dictionary:
		if missing.men == 0: return {"ok": false, "why": "Nobody is missing."}
		return {"ok": true, "undo": [], "text": "Came", "came": {"men": mini(room, missing.men), "vehicles": 0}}
	func act_heal(_a: Dictionary) -> Dictionary: return {"ok": true, "undo": [{"a": "turn", "who": ["alpha"], "facing": 0}], "text": "Well again"}


class Story extends RefCounted:
	func went_off(_first: bool) -> Dictionary: return {}
	func act_do(_a: Dictionary) -> Dictionary: return {"ok": true, "undo": null, "text": "Smoke"}


func _initialize() -> void:
	for x in ["whose_pool", "standing_in", "prices", "a_price_for_the_others", "replacing_losses", "where", "uses_and_waits", "many", "taking_back", "orders", "each_minute", "saving", "a_helper", "without_limits"]:
		await begin()
		print(x.replace("_", " ") + ":")
		call("limits_" + x)
		m.free()
		battle.free()
	print("%d failed" % bad)
	quit(mini(bad, 1))


func _a_battle() -> Battle:
	return Battle2.new()


func begin() -> void:
	await super()
	engine = Engine_.new()
	battle.e = engine
	m._ticked = battle.now
	battle.field = Field2.new()
	men = Men.new()
	men.setup(m)
	units = men
	m.units = men
	men.of["alpha"] = [One.new()]
	m.story = Story.new()
	battle.s.values = {"infantry": {"type": "number", "start": 24, "least": 0, "most": 60}, "supplies": {"type": "number", "start": 50, "least": 0, "most": 100}}
	battle.s.places = {"wall": {"at": [0, 0], "radius": 50}, "farm": {"at": [200, 0], "radius": 50}, "far_end": {"at": [480, 0], "radius": 50}}
	battle.s.seats.god["gods_eye"] = LIMITS.duplicate(true)
	d.counting = load(HOME + "gods_eye/counting.gd").new()
	d.counting._mode = m
	d.counting._limits = load(HOME + "gods_eye/limits.gd")


func squad(at := [1, 1], what := "rifles") -> Dictionary:
	return {"a": "place", "units": [what], "side": "west", "at": at}


const SMOKE := {"a": "do", "steps": [{"smoke": [1, 1], "for": "0:25"}]}


func left() -> Array:
	return [int(engine.v.infantry), int(engine.v.supplies)]


func limits_whose_pool() -> void:
	check(act(1, squad([400, 0])).ok and left() == [24, 50], "somebody without limits pays nothing")
	check(act(2, squad()).ok and left() == [16, 50], "the role with limits pays: %s" % [left()])
	battle.s["gods_eye"] = LIMITS
	check(act(3, SMOKE).ok and act(4, SMOKE).why.begins_with("Not yet: 1:00"), "two who have it from the scenario share one pool")
	check(act(2, SMOKE).ok, "and the role has its own")
	check(d.mine({"who": 4, "seat": ""}).limits.can.smoke.left == 1, "both see what is left")


class Stands_in extends Rights:
	var for_seat := "god"
	func now(who := 0) -> Dictionary: return super(who).merged({"seat": for_seat if who == 0 else ["", "second", "god", "", ""][who]})


# While the one with the role is away, the host does it for them, with what is left to that role and nothing more.
func limits_standing_in() -> void:
	check(act(2, SMOKE).ok, "the one with the role")
	var stands := Stands_in.new()
	stands.of = rights.of
	m.rights = stands
	check(act(0, SMOKE).why.begins_with("Not yet") and act(0, {"a": "remove", "who": ["alpha"]}).why.contains("doesn't have that"), "the host has the same wait and may do no more")
	battle.s.seats.god["side"] = "west"
	var one := act(0, squad())
	check(one.ok and left() == [16, 50] and battle.s.groups[one.made[0]].owner == "story", "pays from the same, and nobody else gets the men")
	check(act(0, order(one.made[0], "a")).ok and act(2, order(one.made[0], "b")).ok, "both can order them")
	check(d.mine({"who": 0, "seat": "boss"}).limits == d.mine({"who": 2, "seat": "god"}).limits, "and both see the same left")
	stands.for_seat = "boss"
	check(act(0, squad([400, 0])).ok and left() == [16, 50] and not d.mine({"who": 0, "seat": "boss"}).has("limits"), "in their own place again nothing is counted")


func limits_prices() -> void:
	for i in 3:
		check(act(2, squad()).ok, "squad %d" % i)
	var no := act(2, squad())
	check(not no.ok and no.why == "Not enough. Infantry: it costs 8, and 0 are left.", no.why)
	check(battle.s.groups.size() == 4 and d.mine({"who": 2, "seat": "god"}).limits.resources == {"infantry": 0.0, "supplies": 50.0}, "nobody came, and the window hears it")
	engine.v.infantry = 60
	units.full = true
	check(not act(2, squad()).ok and left() == [60, 50], "what fails costs nothing")
	units.full = false
	for x in [{"a": "remove", "who": ["alpha"]}, {"a": "run", "event": "dawn"}, {"a": "side_ai", "side": "west", "on": true}, {"a": "own", "who": ["alpha"], "owner": "ai"}, {"a": "copy", "who": ["alpha"], "at": [1, 1]},
			{"a": "place", "units": ["rifles:40"], "side": "west", "at": [1, 1]}.merged({"order": {"do": "hold"}}), squad([1, 1], "mortar"), {"a": "place", "units": ["rifles"], "side": "east", "at": [1, 1]},
			{"a": "do", "steps": [{"smoke": [1, 1], "for": "0:25"}, {"smoke": [9, 9], "for": "0:25"}]}, {"a": "do", "steps": [{"add": "infantry", "by": 50}]}]:
		check(not act(2, x).ok, "refused: %s" % str(x).left(60))
	check(left() == [60, 50] and battle.s.groups.size() == 4, "and nothing changed")


func limits_a_price_for_the_others() -> void:
	battle.s.seats.god.gods_eye.can.squads.units = ["rifles", "tank"]
	battle.s.seats.god.gods_eye.can.erase("tanks")
	check(act(2, squad([1, 1], "tank")).ok and left() == [23, 50], "a tank isn't free where each man costs: %s" % [left()])
	check(not act(2, {"a": "do", "steps": [{"smoke": ["a", "b"], "for": "0:25"}]}).ok, "smoke at no place")


func limits_replacing_losses() -> void:
	battle.s.seats.god.gods_eye.can["losses"] = {"do": "refill", "costs": {"infantry": 1}, "for_each": "man"}
	men.of["alpha"] = [One.new()]
	var ask_for := {"a": "refill", "who": ["alpha"]}
	check(act(2, ask_for).ok and left() == [17, 50], "seven come and seven are paid, although one was left: %s" % [left()])
	men.room = 3
	check(act(2, ask_for).ok and left() == [14, 50], "only three found room")
	engine.v.infantry = 6
	check(not act(2, ask_for).ok and left() == [6, 50], "not more than there are")
	men.missing.men = 0
	check(act(2, ask_for).why == "Nobody is missing." and left() == [6, 50], "nobody missing costs nothing")


func limits_where() -> void:
	check(act(2, squad([100, 0])).why == "Not here. It works only in: wall, farm.", "only in its places")
	men.enemy = Vector3(20, 0, 0)
	check(act(2, squad()).why == "Too close to the enemy. It has to be 30 m away.", "not beside an enemy")
	men.enemy = Vector3(500, 0, 0)
	var mine: String = act(2, squad()).made[0]
	var theirs: String = act(2, squad([200, 0])).made[0]
	check(battle.s.groups[mine].owner == "story" and battle.s.groups[theirs].owner == "player" and battle.s.groups[theirs].seat == "boss", "whose they are goes by the place")
	check(battle.s.groups[theirs].get("players", true) != false, "and whoever has that role can give them orders")
	check(act(2, squad([200, 0]).merged({"owner": "ai"})).ok and battle.s.groups.values()[-1].owner == "player", "and not by what the window says")
	check(left() == [0, 50], "three paid")
	battle.s.seats.god.gods_eye.can.well["places"] = ["farm"]
	check(act(2, {"a": "heal", "who": ["alpha"]}).ok, "healing works anywhere")


func limits_uses_and_waits() -> void:
	check(act(2, SMOKE).ok and act(2, SMOKE).why == "Not yet: 1:00 to wait.", "a wait after it")
	battle.go_on(59.0)
	check(not act(2, SMOKE).ok, "not a second too early")
	battle.go_on(1.1)
	check(act(2, SMOKE).ok, "then it goes")
	battle.go_on(61.0)
	check(act(2, SMOKE).why == "You have used this as often as you can.", "twice and no more")
	d.lost(2, "x")
	ask(2, "in")
	check(not act(2, SMOKE).ok, "also after leaving and coming back")


func limits_many() -> void:
	check(act(2, {"a": "many", "actions": [squad(), squad(), squad(), squad()]}).why.begins_with("Not enough") and battle.s.groups.size() == 1, "four together cost too much, so none comes")
	check(act(2, {"a": "many", "actions": [squad(), SMOKE]}).why == "Do that by itself, one after the other.", "nothing that can't be taken back in the middle")
	check(act(2, {"a": "many", "actions": [squad(), squad([200, 0])]}).why.contains("different people"), "nor for two people at once")
	var no := act(2, {"a": "many", "actions": [squad(), {"a": "order", "who": ["alpha"], "do": "hold"}]})
	check(not no.ok and no.why.contains("those you lead"), "one that isn't allowed: %s" % no.why)
	var before: int = battle.s.groups.size()
	control.who_held = []
	d.counting._ours["gone"] = "god"
	no = act(2, {"a": "many", "actions": [squad(), {"a": "order", "who": ["gone"], "do": "hold"}]})
	check(not no.ok and battle.s.groups.size() == before and left() == [24, 50], "the second one fails, so the first one goes again and nothing is paid: %s" % [left()])
	check(act(2, {"a": "many", "actions": [squad(), squad()]}).ok and left() == [8, 50], "two together")


func limits_taking_back() -> void:
	var n: String = act(2, squad()).made[0]
	check(ask(2, "undo").ok and left() == [24, 50] and not battle.s.groups.has(n), "untouched: all of it comes back")
	check(ask(2, "redo").code == "gone" and left() == [24, 50], "but not for nothing once more")
	n = act(2, squad()).made[0]
	men.of[n][3].state[0] = 0.8
	var no := ask(2, "undo")
	check(no.why == "They have been in the fight, so they can't be taken back." and left() == [16, 50] and battle.s.groups.has(n), "one is wounded: they stay")
	n = act(2, squad()).made[0]
	men.of[n][0].state[1] = 99
	check(not ask(2, "undo").ok, "one has fired")
	n = act(2, squad()).made[0]
	men.of[n].pop_back()
	check(not ask(2, "undo").ok and left() == [0, 50], "one is gone")
	check(act(2, {"a": "heal", "who": ["alpha"]}).ok and left() == [0, 49], "healing costs")
	var before: int = d.steps_of(2).undo_step
	check(d.history.step(before).text != "Well again", "and can't be taken back")
	engine.v.infantry = 8
	n = act(2, squad()).made[0]
	battle.go_on(10.5)
	check(not ask(2, "undo").ok and left() == [0, 54], "whoever has only stood somewhere for a while stays, too: %s" % [left()])
	engine.v.supplies = 49.0
	check(act(2, squad([1, 1], "tank")).ok and left() == [0, 9], "a tank")
	battle.go_on(21.0)
	check(ask(2, "undo").why == "It's too late to take that back.", "that it hasn't fired can't be told for long")


func limits_orders() -> void:
	check(act(2, order("alpha", "a")).why == "You can only give orders to those you lead.", "not to the men of others")
	var n: String = act(2, squad()).made[0]
	check(act(2, order(n, "a")).ok and left() == [16, 50], "to one's own, for nothing")
	var theirs: String = act(2, squad([200, 0])).made[0]
	check(not act(2, order(theirs, "a")).ok, "whoever was brought in for somebody else is theirs")
	battle.s["gods_eye"] = LIMITS
	battle.s.groups.alpha["seat"] = "boss"
	check(ask(0, "act", {"action": order("alpha", "b")}).ok, "a player's own men")
	battle.s.groups.alpha["owner"] = "story"
	check(ask(0, "act", {"action": order("alpha", "c")}).ok, "also while they follow an order from above")
	check(ask(0, "undo").ok and battle.s.groups.alpha["do"] == "b", "an order can be taken back")
	check(ask(0, "redo").ok and battle.s.groups.alpha["do"] == "c", "and given again")


func limits_each_minute() -> void:
	for i in 60:
		battle.go_on(0.5)
	check(left() == [24, 65], "half a minute: %s" % [left()])
	battle.s["gods_eye"] = LIMITS
	for i in 60:
		battle.go_on(0.5)
	check(left() == [24, 80], "a second one with the same resource doesn't make it faster: %s" % [left()])
	engine.v.supplies = 99.0
	for i in 60:
		battle.go_on(0.5)
	engine.v.supplies = 40.0
	battle.go_on(1.0)
	check(left()[1] == 40, "nothing is saved up while it is full: %s" % [left()])


func limits_saving() -> void:
	act(2, SMOKE)
	var n: String = act(2, squad()).made[0]
	var saved = JSON.parse_string(JSON.stringify(d.counting.save()))
	d.counting.load_state(saved)
	check(act(2, SMOKE).why.begins_with("Not yet") and act(2, order(n, "a")).ok, "waits and who is led are still known")
	battle.go_on(61.0)
	check(act(2, SMOKE).ok and not act(2, SMOKE).ok and d.mine({"who": 2, "seat": "god"}).limits.can.smoke.left == 0, "and so are uses")
	for wrong in [{"uses": 3, "ready_at": [], "ours": "x"}, {"uses": {"god": {"smoke": "a", "nothing": 3}, "nobody": {}, "boss": {"smoke": 2}}, "ready_at": {"god": {"smoke": 1e30}, "": {"smoke": 4}}, "ours": {"alpha": 3, "gone": "god"}}]:
		d.counting.load_state(wrong)
		check(d.counting._uses.is_empty() and d.counting._ours.is_empty() and d.counting.mine(2).can.smoke.ready_at <= battle.now + 60.0, "a damaged one: %s" % str(wrong).left(40))


func limits_a_helper() -> void:
	battle.s["gods_eye"] = LIMITS
	var done: Dictionary = d.act("Claude", squad())
	check(done.ok and left() == [16, 50] and done.undo == null, "it pays like the host, and can't take that back")
	check(not d.act("Claude", {"a": "copy", "who": ["alpha"], "at": [1, 1]}).ok, "and is held to the same")


# The same requests at random, with counting.gd there and without it. No scenario has limits here, so everything has to be the same.
func limits_without_limits() -> void:
	battle.s.seats.god.erase("gods_eye")
	var counting = d.counting
	var start: Dictionary = battle.s.duplicate(true)
	var runs := []
	for with in [null, counting]:
		d.counting = with
		battle.s = start.duplicate(true)
		m._count = 0
		d.begin()
		seed(7)
		var said := []
		for i in 300:
			var who := randi() % 5
			var names: Array = battle.s.groups.keys()
			var n: String = names[randi() % names.size()] if not names.is_empty() else "alpha"
			match randi() % 6:
				0, 1: said.append(ask(who, "act", {"action": squad([randi() % 500, 1])}))
				2: said.append(ask(who, "act", {"action": order(n, "abc"[randi() % 3])}))
				3: said.append(ask(who, "act", {"action": {"a": "remove", "who": [n]}}))
				4: said.append(ask(who, "undo", {"anyway": randi() % 2 == 0}))
				5: said.append(ask(who, "redo"))
			battle.go_on(0.5)
		runs.append(JSON.stringify([said, battle.s, d.mine({"who": 1, "seat": "second"}), left()]))
	check(runs[0] == runs[1] and runs[0].length() > 20000, "300 requests, the same letter by letter: %d" % runs[0].length())
