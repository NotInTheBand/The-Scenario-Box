extends SceneTree
# Tests of Gods Eye View in a window that doesn't hold the battle, with a made-up battle, a made-up line that takes its time
# and breaks, and the real panel and 3D view. Whether the game's connection does the same is for a real match to show.
#   godot --headless --no-header --path . --script dev/tests/gods_eye_far.gd

const HOME := "res://scenario_box/"
const STEP := 0.05

var bad := 0
var ran := 0
var made_up: GDScript = load("res://dev/tests/gods_eye_view.gd")      # for its flat field with men on it
var pieces: GDScript = load(HOME + "gods_eye/pieces.gd")
var shown: Callable = load(HOME + "send/parcel.gd").shown
var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json"))
var said := []
var stands_still := false


## The calls of online/way_window.gd, with a battle at the other end. Everything goes through JSON, as on a real line.
class Way extends RefCounted:
	signal board_changed(board: String, keys: Array)
	signal opened()
	signal closed(why: String)
	signal news(what: String, with: Dictionary)
	var delay := 0.1
	var battle: Fake
	var is_open := true
	var asked := []
	var _time := 0.0
	var _count := 0
	var _wanted := {}
	var _boards := {}
	var cared := []
	var _done := {}                  # number -> what waits for its answer
	var _on_the_way := []            # [when, what]
	var _has := 0                    # the last request that the board shows
	func ask(what: String, with: Dictionary, done: Callable) -> int:
		_count += 1
		var n := _count
		asked.append([what, JSON.parse_string(JSON.stringify(with))])
		_done[n] = done
		if not is_open:
			_on_the_way.append([_time + 0.01, _answer.bind(n, {"ok": false, "code": "lost", "why": "The battle can't be reached, so this wasn't done."})])
			return n
		var sent: Dictionary = asked[-1][1]
		_on_the_way.append([_time + delay * 0.5, func() -> void:
			var answer: Dictionary = battle.hear(what, sent)
			battle.last = n
			_on_the_way.append([_time + delay * 0.5, _answer.bind(n, JSON.parse_string(JSON.stringify(answer)))])])
		return n
	func _answer(n: int, answer: Dictionary) -> void:
		if _done.has(n):
			var done: Callable = _done[n]
			_done.erase(n)
			done.call(answer)
	func want(board: String, on: bool) -> void:
		if on: _wanted[board] = 0.0
		else:
			_wanted.erase(board)
			_boards.erase(board)
	func board(name: String) -> Dictionary: return _boards.get(name, {})
	func has_in(_board: String, n: int) -> bool: return _has >= n
	func may_see(b: String) -> bool: return battle.on or b == "eye.mine"
	func care(_board: String, keys: Array) -> void: cared = keys
	func state() -> Dictionary: return {"open": is_open, "slow": false, "delay": delay, "waiting": _done.size()}
	func tick(seconds: float) -> void:
		_time += seconds
		for x in _on_the_way.duplicate():
			if x[0] <= _time and x in _on_the_way:
				_on_the_way.erase(x)
				x[1].call()
		if not is_open: return
		for b in _wanted.keys():
			if not _wanted.has(b) or _time < _wanted[b]: continue
			_wanted[b] = _time + 0.25
			var now: Dictionary = JSON.parse_string(JSON.stringify(battle.board(b)))
			var n := battle.last
			_on_the_way.append([_time + delay * 0.5 + 0.02, _show.bind(b, now, n)])
	func _show(b: String, now: Dictionary, n: int) -> void:
		if not _wanted.has(b): return
		var was: Dictionary = _boards.get(b, {})
		var keys := now.keys().filter(func(k): return now[k] != was.get(k)) + was.keys().filter(func(k): return not now.has(k))
		_boards[b] = now
		if b == "eye": _has = n
		if not keys.is_empty(): board_changed.emit(b, keys)
	func break_it() -> void:
		is_open = false
		_on_the_way = []
		for n in _done.keys(): _answer(n, {"ok": false, "code": "lost", "why": "The connection broke. Look whether it was done."})
		closed.emit("")
	func mend() -> void:
		is_open = true
		opened.emit()


## The least that a battle has to do for it.
class Fake extends RefCounted:
	var may := ["units", "control", "triggers"]
	var on := true
	var last := 0
	var busy := 0
	var side := "west"
	var busy_in := 0
	var steps := []
	var picture := {}
	var ids := {}
	var changed := false             # somebody else changed what the last step did
	var bring := func(_n: String, _action: Dictionary) -> Array: return []
	var _pieces: GDScript
	func hear(what: String, with: Dictionary) -> Dictionary:
		if not on: return {"ok": false, "code": "not_yours", "why": "Anna has the mode now."}
		match what:
			"eye.in" when busy_in > 0:
				busy_in -= 1
				return {"ok": false, "code": "busy", "why": "Still loading."}
			"eye.in": return {"ok": true, "rights": rights()}
			"eye.out": return {"ok": true}
			"eye.fits": return {"ok": with.at[0] < 40.0, "code": "no", "why": "There is no room here.", "note": ""}
			"eye.idle": return {"ok": true, "who": ["bravo", "nobody"], "men": 0, "vehicles": 1}
			"eye.undo":
				if steps.is_empty(): return {"ok": false, "code": "no", "why": "There is nothing to take back."}
				if changed and with.get("anyway") != true: return {"ok": false, "code": "no", "since": [{"who": "Anna", "thing": "groups.eye_group_1", "what": "order"}], "why": "Anna has given it an order since. Press again to take it back all the same."}
				var step: Array = steps.pop_back()
				picture.groups.erase(step[1])
				return {"ok": true, "text": "Taken back"}
			"eye.act":
				if busy > 0:
					busy -= 1
					return {"ok": false, "code": "busy", "why": "Try it again in a moment."}
				var a: Dictionary = with.action
				if a.a == "place":
					if a.at[0] >= 40.0: return {"ok": false, "code": "no", "why": "There is no room here."}
					var n := "eye_group_%d" % (steps.size() + 1)
					picture.groups[n] = {"side": a.side, "title": "Rifle squad", "units": a.units, "men": 2, "men_at_start": 2, "vehicles": 0, "vehicles_at_start": 0, "hurt": 0, "at": a.at, "owner": "ai", "order": {}, "queue": [], "by_host": true}
					ids[n] = bring.call(n, a)
					steps.append(["Placed", n])
					return {"ok": true, "text": "Placed: Rifle squad", "made": [n]}
				return {"ok": true, "text": "Done"}
		return {"ok": false, "code": "no_door"}
	func rights() -> Dictionary: return {"on": on, "why": "" if on else "Anna has the mode now.", "may": may, "alone": false, "side": side}
	func board(b: String) -> Dictionary:
		if not on: return {"rights": rights()} if b == "eye.mine" else {}
		if b == "eye.mine": return {"rights": rights(), "undo": {"text": steps[-1][0], "step": steps.size()} if not steps.is_empty() else {}, "redo": {}}
		return _pieces.cut(picture, {"ids": ids, "needed": ["bravo"], "number_of": func(n): return 4 if n == "#912" else 0})


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	_there_and_back()
	_strange_boards()
	_what_is_left()
	_how_much()
	await _a_match()
	_what_the_mission_says()
	if ResourceLoader.exists(HOME + "online/way_window.gd"):
		_over_the_real_way()
	print("%d checks, %d failed" % [ran, bad])
	quit(mini(bad, 1))


func check(what: String, good: bool) -> void:
	ran += 1
	if not good: bad += 1
	print("%s  %s" % ["ok    " if good else "FAILED", what])


func _some_picture(groups := 3) -> Dictionary:
	var out := {"groups": {}, "events": {"bell": {"name": "The bell", "when": "Alpha is there", "then": "ring", "on": true, "runs": 1, "most": 3, "running": true, "by_host": false, "state": "running", "why": "", "left": 12.0}},
		"places": {"bridge": {"at": [10.0, 20.0], "radius": 30, "name": "Bridge"}, "eye_place_1": {"at": [1.0, 2.0], "radius": 9, "says": ""}, "way": {"path": [[0.0, 0.0], [5.0, 5.0]]}},
		"goals": {"hold": {"text": "Hold it", "state": "open", "side": "west", "by_host": false, "ends": {"finish": "won", "fail": ""}}},
		"sides": {"west": {"men": 0, "vehicles": 0, "ai": false, "led_by": "players", "aim": ""}, "east": {"men": 0, "vehicles": 0, "ai": true, "led_by": "ai", "aim": "goals"}},
		"seats": {"lead": {"side": "west", "title": "Riker", "here": true}}, "own_side": "west", "kinds": [{"unit": "rifles", "type": false, "off": ""}], "limits": {"men": [3, 300, 400], "vehicles": [1, 30, 40]},
		"undo": "x", "redo": "", "paused": false, "alone": false, "skirmish": false, "off": {}, "time": 95.3, "log": [{"t": 3.2, "text": "Placed: Tank"}], "others": {"here": 1, "late": [], "heavy": false, "calls": [], "muted": []}}
	for i in groups:
		out.groups["group_%d" % i] = {"side": "west" if i % 2 == 0 else "east", "title": "Rifle squad %d" % i, "units": ["rifles"], "men": 7, "men_at_start": 8, "vehicles": 0, "vehicles_at_start": 0, "hurt": i % 3, "at": [i * 3.0, 5.0], "owner": "ai", "players": false,
			"order": {"do": "attack", "place": "bridge", "to": [10.0, 20.0]}, "queue": [], "seat": "", "people": {"#912": "Riker"} if i == 0 else {}, "ai_by": "side", "aim": [10.0, 20.0], "why": "The AI of its side leads it", "sprung": false, "skill": "regular", "safe": false, "by_host": false}
	return out


func _through(picture: Dictionary, more := {}) -> Dictionary:
	var board: Dictionary = JSON.parse_string(JSON.stringify(pieces.cut(picture, more)))
	var parts := {}
	for key in board:
		var one: Array = pieces.one(key, board[key], shown)
		if not parts.has(one[0]): parts[one[0]] = {}
		parts[one[0]][one[1]] = one[2]
	return pieces.join(parts, func(n: String): return picture.groups[n].at)


func _there_and_back() -> void:
	var was := _some_picture()
	var now := _through(was, {"ids": {"group_0": [1, 2, 3]}, "needed": ["group_1"], "number_of": func(n: String) -> int: return 55 if n == "#912" else 0})
	var wrong := []
	for part in ["groups", "events", "places", "goals", "seats"]:
		for n in was[part]:
			for field in was[part][n]:
				if field != "people" and now[part][n].get(field) != was[part][n][field] and not (field == "left" and absf(now.events[n].left - 12.0) <= 1.0):
					wrong.append("%s.%s.%s: %s, was %s" % [part, n, field, now[part][n].get(field), was[part][n][field]])
	for w in wrong: print("  ", w)
	check("a picture comes through whole", wrong.is_empty() and now.log[0].text == "Placed: Tank" and now.limits == was.limits and now.time == 95.0)
	check("whole numbers stay whole", now.groups.group_0.men is int and now.groups.group_0.ids == [1, 2, 3] and now.groups.group_0.ids[0] is int)
	check("the sides are counted here", now.sides.west.men == 14 and now.sides.east.men == 7 and now.sides.east.ai)
	check("a person has the number of the match", now.groups.group_0.people == {"#55": "Riker"})
	check("where groups are isn't sent", not pieces.cut(was)["groups.group_0"].has("at"))
	check("nor what undo needs", not str(pieces.cut(was)).contains("undo"))
	# While nothing happens, only the time changes.
	var one: Dictionary = pieces.cut(was)
	was.time += 1.0
	was.events.bell.left -= 1.0
	var two: Dictionary = pieces.cut(was)
	check("a second later only the time is new", one.keys().filter(func(k: String) -> bool: return one[k] != two[k]) == ["now"])


# Another computer can send anything. Whatever comes through has to have the shape on which the screens count.
func _strange_boards() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var odd := [null, true, -1, 1e300, NAN, INF, "", "x\u202ey", "a".repeat(5000), [], {}, [1], [[[]]], [1, "a"], {"do": 3}, {"do": "x", "to": [1, INF]}, [null, {"do": []}], {"#1": 5, "x": "y"}]
	var wrong := []
	for i in 4000:
		var board: Dictionary = pieces.cut(_some_picture(1))
		for j in 3:
			var key: String = board.keys()[dice.randi() % board.size()]
			var fields: Array = board[key].keys() if board[key] is Dictionary else []
			if fields.is_empty() or dice.randf() < 0.1: board[key] = odd[dice.randi() % odd.size()]
			else: board[key][fields[dice.randi() % fields.size()]] = odd[dice.randi() % odd.size()]
		var parts := {}
		for key in board:
			var one: Array = pieces.one(key, board[key], shown)
			if one.is_empty(): continue
			if not parts.has(one[0]): parts[one[0]] = {}
			parts[one[0]][one[1]] = one[2]
		var p: Dictionary = pieces.join(parts, func(_n): return null)
		for g in p.groups.values():
			for field in pieces.ALWAYS.groups:
				var usual = pieces.ALWAYS.groups[field]
				if usual != null and typeof(g.get(field)) != typeof(usual): wrong.append(field)
			for o in [g.order] + g.queue:
				if not o is Dictionary or o.has("do") and not o.do is String or o.has("to") and not is_finite(o.to[1]): wrong.append("order")
			if g.title.length() > 400 or g.title.contains("\u202e"): wrong.append("title")
	check("4,000 damaged boards leave a picture of the right shape", wrong.is_empty())
	for w in wrong.slice(0, 5): print("  ", w)
	check("a name without an entry is nothing", pieces.one("groups", {}, shown).is_empty() and pieces.one("groups.", {}, shown).is_empty() and pieces.one("all.x", {}, shown).is_empty() and pieces.one("nonsense.x", {}, shown).is_empty())


# What a mission lets a God spend, as the battle says it on the board. Another computer's numbers can be anything.
func _what_is_left() -> void:
	var limits := {"resources": {"men": {"name": "men.name", "sign": "men"}, "more": {}}, "can": {"squads": {"do": "bring", "costs": {"men": 1}}, "smoke": {"do": "smoke", "name": "smoke.name"}}}
	var say := func(t) -> String: return "<%s>" % t
	check("no limits, nothing in the picture", pieces.allowance({}, {"resources": {"men": 3}}, say).is_empty())
	var a: Dictionary = pieces.allowance(limits, {"resources": {"men": 12.0, "gold": 99}, "can": {"smoke": {"left": 2, "ready_at": 61.5}, "nukes": {"left": 9}}}, say)
	check("only what the mission has, in its words", a.resources == {"men": 12.0, "more": 0.0} and a.limits.resources.men.name == "<men.name>" and a.limits.can.smoke.name == "<smoke.name>")
	check("uses and waits", a.can == {"squads": {}, "smoke": {"left": 2, "ready_at": 61.5}})
	check("the scenario itself stays as it was", limits.resources.men.name == "men.name")
	for bad in [{}, {"resources": [], "can": 7}, {"resources": {"men": "12"}, "can": {"smoke": "x"}}, {"resources": {"men": INF}, "can": {"smoke": {"left": NAN, "ready_at": []}}}, {"resources": {"men": null}, "can": {"smoke": {"left": 1e300, "ready_at": -INF}}}]:
		var b: Dictionary = pieces.allowance(limits, bad, say)
		check("nonsense is nothing left " + str(bad), b.resources.men == 0.0 and is_finite(b.can.smoke.get("ready_at", 0.0)) and b.can.smoke.get("left", 0) <= 100000)


func _how_much() -> void:
	var was := _some_picture(100)
	var ids := {}
	for i in 100: ids["group_%d" % i] = range(1000 + i * 8, 1008 + i * 8)
	var start := Time.get_ticks_usec()
	var board: Dictionary = pieces.cut(was, {"ids": ids})
	var took := (Time.get_ticks_usec() - start) / 1000.0
	print("        100 groups with 800 men: whole board %d bytes, one group %d, cut in %.1f ms" % [JSON.stringify(board).length(), JSON.stringify(board["groups.group_5"]).length(), took])
	check("a whole board of 100 groups stays below 50 KB", JSON.stringify(board).length() < 50000)


# --- A match ---

var way: Way
var battle: Fake
var far
var panel
var field
var people := {}                     # the numbers of the match
var lag := {}                        # numbers that this window's game doesn't have yet


func _a_match() -> void:
	way = Way.new()
	battle = Fake.new()
	battle._pieces = pieces
	way.battle = battle
	field = made_up.Field.new()
	var land = made_up.Land.new()
	land.map_data = load(HOME + "format/map_data.gd").new()
	land.map_data.setup(words)
	root.add_child(field.g)
	battle.picture = _some_picture(0)
	for i in 4: _unit(i + 1, 0, Vector3(i * 4.0, 0, 0))
	_unit(5, 1, Vector3(60, 0, 0)).set_meta(&"hull", true)
	battle.ids = {"alpha": [1, 2, 3, 4], "bravo": [5]}
	battle.picture.groups = {"alpha": {"side": "west", "title": "Alpha", "units": ["rifles"], "men": 4, "men_at_start": 4, "vehicles": 0, "vehicles_at_start": 0, "at": [6, 0], "owner": "player", "order": {}, "queue": [], "people": {"#912": "Riker"}},
		"bravo": {"side": "east", "title": "Bravo", "units": ["tank"], "men": 0, "men_at_start": 0, "vehicles": 1, "vehicles_at_start": 1, "at": [60, 0], "owner": "ai", "order": {}, "queue": []}}
	battle.bring = func(_n: String, a: Dictionary) -> Array:
		for i in 2:
			_unit(people.size() + 1, 0, Vector3(a.at[0] + i, 0, a.at[1]))
		return [people.size() - 1, people.size()]
	far = load(HOME + "gods_eye/far.gd").new()
	far.number_of = func(u) -> int: return people.find_key(u) if people.find_key(u) != null else 0
	far.unit = func(n: int): return people.get(n) if not lag.has(n) else null
	far.told.connect(func(m: Dictionary) -> void: said.append(m))
	root.add_child(far)
	check("it is ready", far.setup(way, field, land, func(p: String): return load(HOME + p), words) and far.off.keys() == ["keep"])
	# A changed host can send anything where a yes or a no belongs.
	var mine: Dictionary = far._mine.duplicate(true)
	var n := 0
	for bad in [[], {}, "true", 1, null]:
		n += 1
		far._hear_mine({"rights": {"on": bad, "alone": bad, "leader": bad, "why": "Reason %d" % n, "may": []}})
		check("no yes comes out of " + str(bad), far._mine.why == "Reason %d" % n and [far._mine.on, far._mine.alone, far._mine.leader] == [false, false, false] and far._why_of({"ok": bad}) == "The battle didn't do that.")
	far._mine = mine
	var settings: RefCounted = load(HOME + "settings.gd").new()
	settings.file = "user://gods_eye_far_settings.json"
	settings.writer = load(HOME + "format/writer.gd")
	far.settings = settings
	var look: RefCounted = load(HOME + "screens/look.gd").new()
	look.words = JSON.parse_string(FileAccess.get_file_as_string(HOME + "text/en.json"))
	look.follow(settings)
	panel = load(HOME + "screens/gods_eye/panel.gd").new()
	check("so is the same screen as the host's", panel.setup(far, look))
	far.told.connect(panel.show_message)
	panel.said.connect(far.hear)
	root.add_child(panel)

	far.toggle()
	check("no battle, no view", way.asked.is_empty())
	var here := {"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "groups": {}, "unit_types": {"guard": {"says": "Guard", "men": 6}}}
	far.begin(here)
	battle.on = false
	far.toggle()
	go(0.5)
	check("a no is said in the battle's words", last("refused").get("why") == "Anna has the mode now." and not far.is_open())
	battle.on = true
	far.toggle()
	check("it doesn't open before the battle has answered", not far.is_open())
	go(0.6)
	check("then it does", far.is_open() and far.is_inside() and last("opened").inside and panel.desk != null)
	var p: Dictionary = last("picture").picture
	check("groups stand where this window's game has them", p.groups.alpha.at == [6.0, 0.0] and p.groups.bravo.at == [60.0, 0.0])
	check("what the battle allows is allowed here", p.rights.may == ["units", "control", "triggers"])
	check("everybody has the mark of their group", people[1].get_meta(&"scenario_group") == "alpha" and far.units.names_of(people[5]) == ["bravo", "#5"])
	check("the view finds single men", far.view._things(["#2"]) == [people[2]] and far.view._things(["alpha"]).size() == 4)
	check("what can be placed, with the scenario's own", far.units.cards().any(func(c): return c.unit == "guard" and c.type) and far.units.sets().size() > 0)
	check("what the mission needs", far.units.is_needed("bravo") and not far.units.is_needed("alpha"))
	await process_frame

	# Placing
	var place := {"a": "place", "units": ["rifles"], "side": "west", "at": [20.0, 30.0], "owner": "ai"}
	lag = {6: true, 7: true}
	said.clear()
	panel.say_on({"m": "act", "action": place})
	check("nothing is said to be done yet", last("did").is_empty())
	go(0.12)
	check("not even with the answer, until the picture shows it", last("did").is_empty())
	go(0.4)
	check("then it is", last("did").get("ok") == true and last("did").made == ["eye_group_1"] and last("picture").picture.groups.has("eye_group_1") and last("picture").picture.undo == "Placed")
	check("the chosen go first on the line", way.cared == ["groups.eye_group_1"])
	check("and chosen", panel.hand.chosen == ["eye_group_1"])
	check("men who aren't in this window's game yet don't matter", last("picture").picture.groups.eye_group_1.at == null and last("picture").picture.groups.eye_group_1.men == 2)
	go(1.8)
	check("after a while it says that this window is behind", last("waits").get("behind") == true)
	lag = {}
	go(0.6)
	check("until they are there", last("waits").behind == false)
	check("they are found when they come", last("picture").picture.groups.eye_group_1.at == [20.5, 30.0])
	panel.say_on({"m": "act", "action": place.merged({"at": [50.0, 0.0]}, true)})
	go(0.2)
	check("a refusal comes at once, with why", last("did").ok == false and last("did").why == "There is no room here.")
	var asks := way.asked.size()
	far.hear({"m": "act", "n": 90, "action": {"a": "goal", "goal": {"text": "x"}}})
	check("what isn't allowed isn't even asked", last("did").n == 90 and not last("did").ok and way.asked.size() == asks)
	far.hear({"m": "act", "n": 91, "action": {"a": "change", "who": ["#2", "alpha"], "name": "#1 squad"}})
	check("a single man goes by the number of the match", way.asked[-1][1].action.who == ["@2", "alpha"] and way.asked[-1][1].action.name == "#1 squad")
	go(0.6)

	# Room
	said.clear()
	far.units.last_pointed = {"m": "pointed", "at": [50.0, 0.0]}
	check("room: nothing is promised before the answer", far.units.fits(["tank"], "west", [50.0, 0.0]).get("asks") == true)
	for i in 5: far.units.fits(["tank"], "west", [50.0 + i, 0.0])
	check("and it is asked once", way.asked.filter(func(a): return a[0] == "eye.fits").size() == 1)
	go(0.3)
	check("then the screen looks again", not last("pointed").is_empty() and far.units.fits(["tank"], "west", [51.0, 0.0]).ok == false)
	var idle := []
	far.units.ask_idle(func(x: Dictionary) -> void: idle.append(x))
	go(0.3)
	check("who could go", idle.size() == 1 and idle[0].who == ["bravo"] and idle[0].vehicles == 1)

	# The battle has no time. The way has asked twice by then
	said.clear()
	battle.busy = 1
	asks = way.asked.size()
	far.hear({"m": "act", "n": 95, "action": {"a": "heal", "who": ["alpha"]}})
	go(1.8)
	check("busy: it says so and doesn't ask again", way.asked.size() == asks + 1 and last("did").why == "Try it again in a moment.")
	way.news.emit("eye.note", {"who": ["alpha", "nobody", 4], "text": "\"Alpha\" is losing people"})
	check("news of a group", last("note").who == ["alpha"] and last("note").text.begins_with("\"Alpha"))

	# Undo
	battle.changed = true
	far.hear({"m": "undo", "n": 92})
	go(0.4)
	check("somebody changed it since: it asks", last("did").why.contains("Press again") and battle.picture.groups.has("eye_group_1"))
	far.hear({"m": "undo", "n": 93})
	go(0.6)
	check("a second press does it", way.asked[-1][1].get("anyway") == true and last("did").ok and not last("picture").picture.groups.has("eye_group_1"))
	check("their mark is gone, too", not people[6].has_meta(&"scenario_group"))
	battle.changed = false
	panel.say_on({"m": "act", "action": place})
	panel.say_on({"m": "undo"})
	check("undo right behind an act takes the act back, not what the button still says", not way.asked[-1][1].has("step"))
	go(1.0)
	check("and does", not last("picture").picture.groups.has("eye_group_1"))

	# A slow line
	way.delay = 7.0
	said.clear()
	panel.say_on({"m": "act", "action": place})
	go(0.3)
	check("a moment isn't worth a word", last("waits").count == 0 and last("waits").of.size() == 1)
	go(0.3)
	check("then it says that something waits", last("waits").count == 1 and not last("waits").slow and last("waits").of[0].action.at == [20.0, 30.0])
	check("the screen says so", panel.desk._waits.visible and panel.desk._waits.text == look.words["eye.waits"])
	check("and the view shows where it will stand", far.view._waits.size() == 1 and far.view._waits[0].at == [20.0, 30.0])
	await process_frame
	go(5.0)
	check("and that the line is slow", last("waits").slow and panel.desk._waits.text == "The connection is slow. Still on the way: 1")
	go(6.0)
	check("until it is done", last("waits").count == 0 and last("did").ok and not panel.desk._waits.visible and far.view._waits.is_empty())
	panel.desk.show_tidy()
	check("who could go is asked, not guessed", panel.desk._tidy == null)
	go(8.0)
	check("and shown when the battle has answered", panel.desk._tidy != null and panel.hand.chosen == ["bravo"])
	panel.desk.end_tidy()
	way.delay = 0.1
	go(4.0)

	# It breaks
	stands_still = true
	go(2.0)
	check("a moment without news isn't worth a word", not last("waits").get("behind", false))
	go(1.5)
	check("after that it says that the picture is old", last("waits").behind and panel.desk._waits.visible)
	stands_still = false
	go(1.5)
	check("until news come again", not last("waits").behind and not panel.desk._waits.visible)
	panel.say_on({"m": "act", "action": place})
	way.break_it()
	go(0.1)
	check("the line breaks: nobody knows whether it was done, and it says so", last("did").code == "lost" and last("did").why.begins_with("The connection broke") and not last("waits").open and far.is_open())
	panel.say_on({"m": "act", "action": place})
	go(0.1)
	check("without a line it says that nothing was done", last("did").why.contains("wasn't done"))
	way.mend()
	go(0.5)
	check("it is back", last("waits").open and last("picture").picture.groups.has("alpha"))

	# A battle of one's own in the second program may be paused from above, one with others may not
	check("with others there is no pause", not last("picture").picture.alone)
	far.alone = func() -> bool: return true
	go(0.6)
	far.hear({"m": "act", "n": 97, "action": {"a": "time", "paused": true}})
	go(0.1)
	check("alone it stands still at once, and the picture says so", paused and last("did").ok and last("picture").picture.alone and last("picture").picture.paused)
	far.hear({"m": "act", "n": 98, "action": {"a": "time", "paused": false}})
	check("and goes on", not paused)
	far.hear({"m": "act", "n": 99, "action": {"a": "time", "paused": true}})
	far.close()
	check("whoever leaves the view doesn't leave the battle standing", not paused)
	far.alone = Callable()
	far.toggle()
	go(0.6)

	# The end of the right
	said.clear()
	battle.on = false
	go(0.6)
	check("whoever loses the mode goes back, with why", not far.is_open() and last("closed").why == "Anna has the mode now." and way._wanted.is_empty())
	check("nobody keeps a mark", people.values().all(func(u): return not u.has_meta(&"scenario_group")))
	check("the player's own picture is back", field.g.hud.visible and field.g.command.visible)
	battle.on = true
	far.toggle()
	far.toggle()
	go(0.6)
	check("pressed twice opens it once", far.is_open() and said.filter(func(m): return m.m == "opened").size() == 1)
	far.end("The battle is over.")
	check("the battle ends", last("closed").why == "The battle is over.")

	# Somebody without soldiers: it opens by itself
	battle.side = ""
	far.begin(here)
	said.clear()
	far.view._went = {"who": null, "when": 0}
	battle.busy_in = 2
	far.open_by_itself()
	go(0.6)
	check("while somebody loads it waits without a word", not far.is_open() and last("refused").is_empty())
	go(3.0)
	check("then it opens, above the players' first group", far.is_inside() and last("opened").inside and far.view._went.who == "alpha")
	panel.say_on({"m": "close"})
	check("Escape leaves just watching, and it says how to come back", last("closed").watch and panel._why != null)
	go(3.0)
	check("it doesn't come back by itself", not far.is_open())
	far.toggle()
	far.view._went = {"who": null, "when": 0}
	go(0.6)
	check("the key brings it back, where it was", far.is_inside() and far.view._went.who == null)
	way.news.emit("eye.closed", {"why": "Anna took it back."})
	check("news that it is over", last("closed").why == "Anna took it back." and not far.is_open())
	far.toggle()
	go(0.6)
	far.end("The battle is over.")
	check("the end isn't watching", not last("closed").watch)
	far.begin(here)
	said.clear()
	battle.busy_in = 100
	far.open_by_itself()
	go(1.0)
	far.toggle()
	far.toggle()
	go(3.0)
	check("a key press goes first", last("refused").why == "Still loading.")
	battle.busy_in = 0
	battle.on = false
	said.clear()
	far.open_by_itself()
	go(3.0)
	check("a no is said once", said.filter(func(m): return m.m == "refused").size() == 1 and not far.is_processing())
	battle.on = true
	far.end()
	await process_frame
	far.let_go()
	DirAccess.remove_absolute(settings.file)
	panel.free()
	await process_frame
	far.free()
	field.g.free()


# The real live_story.gd beside the real story engine, and what a window without them says to the same questions.
func _what_the_mission_says() -> void:
	var tests: GDScript = load("res://dev/tests/gods_eye_story.gd")
	var get_part := func(path: String): return load(HOME + path)
	var b = tests.Battle.new()
	b.reader = load(HOME + "format/reader.gd").new()
	b.reader.words_list = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	b.reader.open(tests.PACK)
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(b.reader, get_part)
	checker.check()
	b.story = load(HOME + "story/engine.gd").new()
	b.story.setup(b.reader.for_play("bridge"), b, {"seats": {"assault": "player"}})
	b.story.hear({"m": "placed", "missing": []})
	b.run(1.0)
	var story = load(HOME + "gods_eye/live_story.gd").new()
	story.start(get_part, b, b.reader.words_list)
	var quick: GDScript = load(HOME + "gods_eye/quick.gd")
	var about := {"them": ["guards"], "side": "east", "home": [30, 40], "at": [30, 40]}
	var draft: Dictionary = quick.empty(about)
	draft.when = {"enters": [40, 50, 25], "who": "platoon"}
	draft["do"] = [{"bring": "rifles", "side": "east", "at": [10, 20], "do": "attack", "place": [40, 50, 25]}, {"say": "More of them!", "from": null}, {"goal": "Hold out", "side": "west"}]
	var action: Dictionary = quick.action(draft, {})
	var did: Dictionary = story.act_trigger(action)
	check("a trigger from above, in the real story: " + str(did.get("why", "")), did.ok)
	if not did.ok: return
	var picture := _some_picture(0)
	picture.events = story.events()
	picture.goals = story.goals()
	picture.places = story.scenario().places
	picture.time = 20.0
	picture.others.calls = [{"who": 2, "name": "Anna", "ago": 5.0, "at": Vector2(1, 2)}]
	var board: Dictionary = JSON.parse_string(JSON.stringify(pieces.cut(picture, pieces.of_story(story))))
	var one := [far_with(b.reader.for_play("bridge"), board)]
	var there = one[0].story
	var n: String = did.made.filter(func(x): return story.events().has(x))[0]
	var plain := func(x): return JSON.parse_string(JSON.stringify(x))
	check("the same people", plain.call(there.people()) == plain.call(story.people()) and not story.people().is_empty())
	check("the same units that still wait", there.waiting_groups() == story.waiting_groups() and not story.waiting_groups().is_empty())
	check("the same triggers", plain.call(there.events_of_the_scenario()) == plain.call(story.events_of_the_scenario()))
	for part in ["places", "goals", "values", "music", "sounds", "talks", "seats"]:
		var both := [there, story].map(func(x): return x.scenario().get(part, {}).keys().filter(func(k): return not k.begins_with("eye_")))
		check("the same %s to choose from: %s" % [part, both], both[0] == both[1])
	var here: Dictionary = quick.draft_of(story.events()[n].event, story.scenario(), 20.0)
	check("changing a trigger from above begins with the same sentence", plain.call(quick.draft_of(there.far._parts.events[n].event, there.scenario(), 20.0)) == plain.call(here) and here.do[0].has("bring") and here.do[1].has("say") and here.do[2].has("goal"))
	var call: Dictionary = pieces.join(there.far._parts, func(_x): return null).others
	check("somebody calls", call.calls.size() == 1 and call.calls[0].name == "Anna" and call.calls[0].ago == 5.0 and call.calls[0].has("at") and not call.can_mute)
	# Why not
	var line = there.far.way
	check("the reasons come later", there.why_not("pressure").is_empty() and line.asked == [["eye.why_not", {"event": "pressure"}]])
	line.answer.call({"ok": true, "why_not": plain.call(story.why_not("pressure"))})
	check("then they are the same", plain.call(there.why_not("pressure")) == plain.call(story.why_not("pressure").map(func(c): return {"text": c.text, "met": c.met, "have": float(c.have) if c.have != null else null, "need": float(c.need) if c.need != null else null})) and line.asked.size() == 1)
	there.far._clock += 1.1
	there.why_not("pressure")
	line.answer.call({"ok": false, "code": "busy", "why": "x"})
	check("a no leaves the last ones", there.why_not("pressure").size() > 0 and line.asked.size() == 2)
	# Shapes that nobody agreed on
	for bad_one in [{"event": 4}, {"event": {"when": 1, "do": []}}, {"event": {"when": {}, "do": [1]}}, {"with": 3}, {"with": {"groups": {"eye_1": {"units": []}}}}, {"with": {"talks": {"eye_1": {"lines": [3]}}}}, {"with": {"groups": {"guards": {"side": "east", "units": ["rifles"], "at": [1, 2]}}}}]:
		var got: Array = pieces.one("events.eye_9", bad_one, shown)
		check("left out: " + JSON.stringify(bad_one), not got[2].has("event") and got[2].get("with", {}).is_empty())
	var deep = []
	for i in 100: deep = [deep]
	var much := []
	for i in 200: much.append(range(200))
	var held: Array = pieces.one("events.eye_9", {"event": {"when": {}, "do": [{"a": deep}, {"b": much}]}}, shown)
	check("no end of data doesn't get in", JSON.stringify(held).length() < 100000)
	there.far.free()
	b.story = null             # they hold each other


class Silent extends RefCounted:
	var asked := []
	var answer: Callable
	func ask(what: String, with: Dictionary, done: Callable) -> int:
		asked.append([what, with])
		answer = done
		return asked.size()
	func state() -> Dictionary: return {"open": true}


func far_with(scenario: Dictionary, board: Dictionary) -> Node:
	var f = load(HOME + "gods_eye/far.gd").new()
	f.way = Silent.new()
	f._pieces = pieces
	f._shown = shown
	f._scenario = scenario
	f.story = f.OurStory.new()
	f.story.far = f
	for key in board:
		var one: Array = pieces.one(key, board[key], shown)
		if not f._parts.has(one[0]): f._parts[one[0]] = {}
		f._parts[one[0]][one[1]] = one[2]
	return f


# The same over online/way_*.gd, with a made-up cable, for two windows at once.
func _over_the_real_way() -> void:
	var tests: GDScript = load("res://dev/tests/way.gd")
	var luck := RandomNumberGenerator.new()
	var net := {}
	tests.Wire.clock = 0.0
	var wire := func(number: int, id: int):
		var w = tests.Wire.new()
		w.me = number; w.all = net; w.luck = luck
		net[number] = w
		if number != 1: net[1].ids[number] = id
		return w
	var there = load(HOME + "online/way_battle.gd").new()
	there.line_script = load(HOME + "online/way_line.gd")
	there.wire = wire.call(1, 0)
	there.who_is = func(id: int, own: bool) -> Dictionary: return {} if own else {"seat": "god", "side": "west", "name": "Player %d" % id}
	battle = Fake.new()
	battle._pieces = pieces
	battle.picture = _some_picture(60)
	battle.ids = {"group_0": [1]}
	battle.on = true
	there.door("eye", func(_who, what: String, with: Dictionary, _ticket): return battle.hear(what, with))
	there.put_board("eye", {"from": func(_who): return battle.board("eye"), "may": func(_who): return battle.on, "every": 0.25})
	there.put_board("eye.mine", {"from": func(_who): return battle.board("eye.mine"), "may": func(_who): return true, "every": 0.25})
	there.begin()
	field = made_up.Field.new()
	root.add_child(field.g)
	people = {}
	_unit(1, 0, Vector3(5, 0, 5))
	var ways := []
	var fars := []
	var heard := [[], []]
	for i in 2:
		var w = load(HOME + "online/way_window.gd").new()
		w.line_script = there.line_script
		w.wire = wire.call(500 + i, 76 + i)
		w.begin()
		ways.append(w)
		var f = load(HOME + "gods_eye/far.gd").new()
		f.unit = func(n: int): return people.get(n)
		root.add_child(f)
		f.setup(w, field, made_up.Land.new(), func(p: String): return load(HOME + p), words, false)
		f.off["view"] = "Without the 3D view."
		f.told.connect(func(m: Dictionary) -> void: heard[i].append(m))
		f.begin({"sides": {}, "groups": {}})
		fars.append(f)
	var pass_ := func(seconds: float) -> void:
		for i in roundi(seconds / STEP):
			tests.Wire.clock += STEP
			for n in net: net[n].arrive()
			there.tick(STEP)
			battle.picture.time += STEP
			for w in ways: w.tick(STEP)
			for f in fars:
				if f.is_processing(): f._process(STEP)
	var of := func(i: int, m: String) -> Array: return heard[i].filter(func(x): return x.m == m)
	pass_.call(2.0)
	for f in fars: f.toggle()
	pass_.call(3.0)
	check("real way: both windows see the whole picture", fars.all(func(f): return f.is_open() and f._picture.groups.size() == 60 and f._picture.groups.group_7 == fars[0]._picture.groups.group_7))
	var before: int = net[1].sent
	pass_.call(10.0)
	print("        two windows of 60 groups in which nothing happens: %d bytes a second for each" % ((net[1].sent - before) / 20))
	fars[1].hear({"m": "act", "n": 1, "action": {"a": "place", "units": ["rifles"], "side": "west", "at": [20.0, 30.0]}})
	pass_.call(1.0)
	check("real way: what one places, both see", of.call(1, "did").back().ok and of.call(0, "did").is_empty() and fars.all(func(f): return f._picture.groups.has("eye_group_1")))
	fars[1].hear({"m": "act", "n": 2, "action": {"a": "place", "units": ["rifles"], "side": "west", "at": [50.0, 30.0]}})
	pass_.call(1.0)
	check("real way: only who asked hears the refusal", of.call(1, "did").back().why == "There is no room here." and of.call(0, "did").is_empty())
	net[501].cut()
	pass_.call(1.0)
	check("real way: a cut leaves it open and says so", fars[1].is_open() and of.call(1, "waits").back().open == false)
	battle.picture.groups.erase("group_9")
	net[501].works = true
	pass_.call(6.0)
	check("real way: back, and what went meanwhile is gone", of.call(1, "waits").back().open and not fars[1]._picture.groups.has("group_9"))
	fars[1].hear({"m": "undo", "n": 3})
	pass_.call(1.0)
	check("real way: undo", of.call(1, "did").back().ok and fars.all(func(f): return not f._picture.groups.has("eye_group_1")))
	battle.on = false
	pass_.call(2.0)
	check("real way: the right ends for both, with why", range(2).all(func(i): return not fars[i].is_open() and of.call(i, "closed").back().why == "Anna has the mode now."))
	battle.on = true
	fars[0].toggle()
	pass_.call(2.0)
	there.end()
	pass_.call(2.0)
	check("real way: the battle ends", not fars[0].is_open() and of.call(0, "closed").back().why == "The battle is over.")
	for w in ways: w.end()
	for f in fars: f.free()
	field.g.free()


func go(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		if not stands_still: battle.picture.time += STEP
		way.tick(STEP)
		if far.is_processing(): far._process(STEP)


func last(m: String) -> Dictionary:
	for i in range(said.size() - 1, -1, -1):
		if said[i].m == m: return said[i]
	return {}


func _unit(number: int, team: int, at: Vector3) -> Node3D:
	var u = made_up.Unit.new(team, "")
	u.remove_meta(&"scenario_group")
	field.g.add_child(u)
	u.position = at
	(field.g.soldiers if team == 0 else field.g.vehicles).append(u)
	people[number] = u
	return u
