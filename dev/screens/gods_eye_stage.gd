extends Node2D
## A made-up battle for trying the screen of Gods Eye View: it stands in for the mode and for the 3D view, seen from straight
## above. It carries out most actions in the simplest way, so that the screen can be used with a mouse as if it were the game.

signal told(message: Dictionary)

const METRE := 4.0                     # pixels
const PACE := 4.0                      # metres a second

var look: RefCounted
var words_list := {}
var load_part: Callable
var settings: RefCounted
var units = null
var story: Story                       # says why triggers wait
var key := func() -> String: return "F7"
var signs: RefCounted
var view = null

var picture := {}
var heard := []                        # every message of the screen
var refused := []                      # what the mode would say to actions that aren't right
var chosen := []
var hold := {}
var middle := Vector2.ZERO             # what the camera looks at

var _undo := []
var _made := 0
var _since := 0.0
var _from := Vector2.INF
var _drag := ""
var _mouse := Vector2.ZERO


class Story extends RefCounted:
	func why_not(_n: String) -> Array: return [{"text": "Alpha has lost half", "met": false, "have": 6, "need": 4}]
	func scenario() -> Dictionary: return {}
	func events_of_the_scenario() -> Dictionary: return {}
	func waiting_groups() -> Dictionary: return {}
	func people() -> Dictionary: return {"riker": {"name": "Commander Riker", "here": true}, "hq": {"name": "Command", "here": false}}


func land() -> Dictionary:
	return {"survey": {"half": 260.0, "streets": [{"points": [[-120, 60], [-90, 40]], "width": 6}], "bridges": [{"at": [10, 2], "facing": 75}],
		"houses": [{"at": [-95, 60], "size": [12, 9]}, {"at": [-110, 48], "size": [10, 10]}, {"at": [-78, 62], "size": [14, 9]}],
		"country": {"roads": {"road": {"points": [[-260, 76], [-200, 60], [200, -50], [260, -66]], "width": 7}}, "rivers": {"river": {"points": [[20, -260], [15, -130], [4, -20], [24, 40], [10, 130], [14, 260]], "width": 12}},
			"woods": {"wood": {"outline": [[60, 40], [120, 30], [140, 90], [80, 110]], "density": 70}}, "towns": {"mill": {"at": [-95, 55], "radius": 40, "kind": "town", "name": "Mill"}}}},
		"map": {"country": {"fords": {"ford": {"at": [12, 90], "width": 30}}, "hills": {"hill": {"kind": "hill", "points": [[-60, -120]], "width": 120, "height": 14}}, "lakes": {"lake": {"kind": "lake", "points": [[130, -140]], "width": 80}}}, "works": {"line": {"kind": "trench", "points": [[40, -30], [60, -10], [56, 20]]}}}}


func unit_types() -> Dictionary:
	return {"guard": {"name": "Riker's guard", "from": "rifles"}}


func _init() -> void:
	story = Story.new()
	picture = {"groups": {}, "events": {"opening": {"name": "The convoy comes", "when": "it has been 2:00 since the start", "then": "send in Convoy, order Convoy to go to Bridge", "on": true, "runs": 0, "running": false, "by_host": false, "state": "waiting", "why": "", "left": 0.0},
		"alarm": {"name": "Alarm", "when": "West is in Bridge", "then": "show the title \"They know\"", "on": true, "runs": 1, "running": false, "by_host": false, "state": "done", "why": "", "left": 0.0}}, "places": {}, "goals": {"bridge": {"text": "Hold the bridge until the convoy is across", "state": "open"}, "crew": {"text": "Bring the crew home", "state": "done"}},
		"sides": {"west": {"men": 0, "vehicles": 0}, "east": {"men": 0, "vehicles": 0}}, "own_side": "west", "inside": true, "window": false, "undo": "", "redo": "", "paused": false, "alone": true, "meanwhile": "go_on",
		"commander": {"on": false, "why": "", "role": "commander", "sides": [], "bring": true, "fire": false, "most": 100, "pace": 20.0, "wish": "", "paused": false, "plan": "", "heard": false, "silent": false, "waits": false, "locked": 0, "can": "", "can_ask": false, "alone": true, "path": "/somewhere/commander", "steps": []},
		"rights": {"may": ["units", "control", "triggers", "effects", "messages"]}, "off": {}, "log": [], "time": 93.0, "limits": {"men": [0, 300, 400]},
		"seats": {"assault": {"title": "Commander Riker", "side": "west", "here": true}}}
	for one in [["alpha", "Alpha", "rifles", "west", -55, 20], ["bravo", "Bravo", "rifles", "west", -30, 38], ["guns", "", "mg", "west", -20, 10], ["hammer", "Hammer", "tank", "west", -70, -10],
			["e1", "", "rifles", "east", 45, -25], ["e2", "", "rifles", "east", 62, 0], ["e3", "", "at", "east", 38, 20], ["e4", "Lookout", "recon", "east", 20, -45], ["e5", "", "ifv", "east", 75, -40]]:
		_add(one[0], one[1], [one[2]], one[3], Vector2(one[4], one[5]))
	picture.groups.alpha.merge({"men": 6, "hurt": 1, "order": {"do": "attack", "at": [30, 0]}, "queue": [{"do": "search", "at": [40, 0]}, {"do": "hold", "at": [40, 0]}]}, true)
	picture.groups.alpha.owner = "story"
	picture.groups.bravo.owner = "player"
	picture.groups.guns.merge({"owner": "player", "players": false, "seen": true}, true)
	picture.groups.hammer.owner = "player"


func _add(id: String, title: String, kinds: Array, side: String, at: Vector2) -> void:
	var men := 0
	var vehicles := 0
	for k in kinds:
		var kind := str(k).get_slice(":", 0)
		if kind in ["truck", "apc", "ifv", "tank"]:
			vehicles += 1
			men += 3
		else:
			men += {"rifles": 8, "engineers": 6, "snipers": 2, "medic": 1, "guard": 8}.get(kind, 4)
	picture.groups[id] = {"side": side, "title": title, "units": kinds, "men": men, "men_at_start": men, "vehicles": vehicles, "vehicles_at_start": vehicles, "hurt": 0,
		"at": [at.x, at.y], "owner": "story", "players": true, "order": {}, "queue": []}


func tell() -> void:
	for side in picture.sides:
		var own: Array = picture.groups.values().filter(func(g): return g.side == side)
		picture.sides[side].men = own.reduce(func(sum, g): return sum + g.men, 0)
		picture.sides[side].vehicles = own.reduce(func(sum, g): return sum + g.vehicles, 0)
	picture.limits.men[0] = picture.sides.west.men + picture.sides.east.men
	# As a copy, like something that comes from elsewhere.
	told.emit({"m": "picture", "picture": picture.duplicate(true)})


func hear(message: Dictionary) -> void:
	heard.append(message)
	match message.m:
		"chosen":
			chosen = message.who
		"hold":
			hold = message.action
		"go":
			if message.has("who") and picture.groups.has(message.who[0]):
				var at: Array = picture.groups[message.who[0]].at
				middle = Vector2(at[0], at[1])
		"window":
			picture["window"] = message.on
			told.emit({"m": "window", "on": message.on})
			tell()
		"inside", "close":
			if message.m == "inside" or picture.window:
				picture.inside = message.m == "inside"
				told.emit({"m": "inside", "on": picture.inside})
				tell()
		"commander":
			_command(message)
			tell()
		"meanwhile":
			picture.meanwhile = message.how
			tell()
		"act":
			# The same check that the mode does.
			var wrong: String = load_part.call("gods_eye/actions.gd").wrong(message.action)
			if wrong != "":
				refused.append(wrong)
			pay(message.action)
			_act(message.action, message.n)
		"undo":
			_act({"a": "undo"}, message.n)


# What the battle takes for it, with limits.
func pay(action: Dictionary) -> void:
	var now: Dictionary = picture.get("allowance", {})
	if now.is_empty():
		return
	var men := func(units) -> Dictionary: return {"men": units.reduce(func(sum: int, u: String) -> int: return sum + words_list.units[u].get("men", 0), 0), "vehicles": units.count("tank")}
	var about := func(who) -> Dictionary: return {"men": 0, "vehicles": 0, "sides": who.map(func(n: String) -> String: return picture.groups[n].side)}
	var bill: Dictionary = load_part.call("gods_eye/limits.gd").bill(now.limits, action, picture.own_side, men, about)
	if bill.why != "":
		refused.append("The mission doesn't have that: %s" % [action])
	for r in bill.price:
		now.resources[r] -= bill.price[r]
	for entry in bill.times:
		var e: Dictionary = now.limits.can[entry]
		if e.has("most"):
			now.can[entry].left -= bill.times[entry]
		if e.has("rest"):
			now.can[entry].ready_at = picture.time + 60.0


# The AI commander, as assistant/commander.gd would answer.
func _command(m: Dictionary) -> void:
	var c: Dictionary = picture.commander
	match m["do"]:
		"on":
			c.merge({"on": true, "role": m.role, "sides": m.sides, "wish": m.wish}, true)
		"off":
			c.on = false
		"pause":
			c.paused = m.on
		"free":
			c.locked = 0
		"take_back":
			for x in c.steps:
				if x.n == m.n:
					x.gone = true
		"set":
			for k in m:
				if c.has(k):
					c[k] = m[k]


func _act(a: Dictionary, n: int) -> void:
	var before: Dictionary = picture.groups.duplicate(true)
	var text := ""
	match a.a:
		"place":
			_made += 1
			_add("eye_%d" % _made, "", a.units, a.side, Vector2(a.at[0], a.at[1]))
			picture.groups["eye_%d" % _made].merge({"by_host": true, "owner": a.owner}, true)
			text = "Placed: %s" % words_list.units.get(a.units[0], {}).get("says", a.units[0])
		"copy":
			for who in a.who:
				_made += 1
				picture.groups["eye_%d" % _made] = picture.groups[who].duplicate(true)
				picture.groups["eye_%d" % _made].at = a.at
			text = "Copied"
		"remove":
			for who in a.who:
				picture.groups.erase(who)
			text = "Removed %d" % a.who.size()
		"heal":
			for who in a.who:
				picture.groups[who].men += picture.groups[who].hurt
				picture.groups[who].hurt = 0
			text = "Healed"
		"change":
			for who in a.who:
				picture.groups[who].merge(a, true)
				if a.has("name"):
					picture.groups[who].title = a.name
			text = "Changed"
		"put":
			for who in a.who:
				picture.groups[who].at = a.at
			text = "Moved"
		"own":
			for who in a.who:
				picture.groups[who].owner = a.owner
		"players":
			for who in a.who:
				picture.groups[who].players = a.on
		"unqueue":
			for who in a.who:
				picture.groups[who].queue.remove_at(picture.groups[who].queue.size() - 1 - a.behind)
		"clear_queue":
			for who in a.who:
				picture.groups[who].queue = []
		"order":
			for who in a.who:
				var order := a.duplicate()
				for key in ["a", "who", "queue"]:
					order.erase(key)
				if a.get("queue", false) and not picture.groups[who].order.is_empty():
					picture.groups[who].queue.append(order)
				else:
					picture.groups[who].order = order
					picture.groups[who].queue = []
			text = "%s: %d" % [words_list.orders.get(a.do, {"menu": "Wait"}).menu, a.who.size()]
		"side_ai":
			picture.sides[a.side].merge({"ai": a.on, "aim": a.get("aim", "goals")}, true)
			text = "The AI leads %s" % a.side if a.on else "The AI lets go of %s" % a.side
		"goal":
			if not words_list.goals.has(a.goal.get("do")):
				refused.append("A goal without a kind that the scenario knows: %s" % [a.goal])
			_made += 1
			picture.goals["eye_goal_%d" % _made] = {"text": a.goal.text, "state": "open"}
			text = "New goal"
		"trigger":
			if a.event == null:
				picture.events.erase(a.name)
				text = "Taken away"
			else:
				_made += 1
				var event_name: String = a.get("name", "eye_event_%d" % _made)
				var tell_: RefCounted = load_part.call("story/tell.gd").new()
				tell_.setup(words_list)
				var says: Dictionary = tell_.event(a.event)
				picture.events[event_name] = {"name": says.when, "when": says.when, "then": says.then, "on": true, "runs": 0, "running": false, "by_host": true, "state": "waiting", "why": "", "left": 0.0, "event": a.event}
				text = "Trigger added"
		"many":
			for x in a.actions:
				_act(x, -1)
			text = a.text
		"run":
			picture.events[a.event].merge({"state": "running", "left": 12.0, "runs": 1}, true)
			text = "Set off"
		"stop", "listen":
			picture.events[a.event].state = "waiting" if a.get("on", false) else "off"
			text = "Turned on" if a.get("on", false) else "Turned off"
		"undo":
			if not _undo.is_empty():
				picture.groups = _undo.pop_back()[0]
				text = "Undone"
		"time":
			picture.paused = a.paused
		"do":
			text = "Shells are on their way"
		"say":
			text = "Sent"
	if not a.a in ["undo", "time", "do", "say"]:
		_undo.append([before, text])
	if text != "":
		picture.log.append({"t": picture.time, "text": text})
	picture.undo = _undo[-1][1] if not _undo.is_empty() else ""
	told.emit({"m": "did", "n": n, "ok": true, "text": text, "made": picture.groups.keys().filter(func(g): return not before.has(g))})
	tell()


func _process(seconds: float) -> void:
	if not picture.paused:
		picture.time += seconds
		for g in picture.groups.values():
			var to = g.order.get("at") if g.order is Dictionary else null
			if to is Array:
				var at := Vector2(g.at[0], g.at[1]).move_toward(Vector2(to[0], to[1]), PACE * seconds)
				g.at = [at.x, at.y]
				if at == Vector2(to[0], to[1]):
					g.order = g.queue.pop_front() if not g.queue.is_empty() else {}
	_since += seconds
	if _since > 0.25:
		_since = 0.0
		tell()
	queue_redraw()


# --- The view ---

func to_ground(p: Vector2) -> Vector2:
	return (p - get_viewport_rect().size * 0.5) / METRE + middle


func to_screen(at: Array) -> Vector2:
	return (Vector2(at[0], at[1]) - middle) * METRE + get_viewport_rect().size * 0.5


func group_at(p: Vector2) -> String:
	for n in picture.groups:
		if Rect2(to_screen(picture.groups[n].at) - Vector2(24, 17), Vector2(48, 34)).has_point(p):
			return n
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		var at := to_ground(event.position)
		told.emit({"m": "pointed", "at": [at.x, at.y], "who": group_at(event.position), "seen": at.x > 20})
	if not event is InputEventMouseButton or not event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	var on := group_at(event.position)
	var at := to_ground(event.position)
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_from = event.position
		_drag = on
		return
	var with := {"shift": event.shift_pressed, "ctrl": event.ctrl_pressed, "alt": event.alt_pressed, "double": event.double_click}
	if event.pressed:
		told.emit({"m": "clicked", "at": [at.x, at.y], "who": on, "button": "right"}.merged(with))
	elif event.button_index == MOUSE_BUTTON_LEFT and _from != Vector2.INF:
		if _from.distance_to(event.position) < 6.0 or not hold.is_empty():
			told.emit({"m": "clicked", "at": [at.x, at.y], "who": on, "button": "left"}.merged(with))
		elif _drag != "":
			told.emit({"m": "dragged", "who": chosen if _drag in chosen else [_drag], "at": [at.x, at.y], "done": true})
		else:
			var box := Rect2(_from, Vector2.ZERO).expand(event.position)
			told.emit({"m": "boxed", "who": picture.groups.keys().filter(func(n): return box.has_point(to_screen(picture.groups[n].at)))}.merged(with))
		_from = Vector2.INF


func _draw() -> void:
	var all := get_viewport_rect()
	draw_rect(all, Color(0.30, 0.33, 0.25))
	for i in 40:
		var p := to_screen([sin(i * 7.7) * 190.0, cos(i * 3.1) * 110.0])
		draw_circle(p, 14.0 + 9.0 * sin(i * 2.3), Color(0.22, 0.27, 0.19))
	draw_line(to_screen([-200, 60]), to_screen([200, -50]), Color(0.52, 0.47, 0.37), 22, true)
	draw_polyline([to_screen([15, -130]), to_screen([4, -20]), to_screen([24, 40]), to_screen([10, 130])], Color(0.28, 0.37, 0.43), 40, true)
	for n in picture.groups:
		var g: Dictionary = picture.groups[n]
		var p := to_screen(g.at)
		var colour: Color = look.OURS if g.side == "west" else look.THEIRS
		if n in chosen:
			var last := p
			for o in [g.order] + g.queue:
				if o is Dictionary and o.has("at"):
					draw_dashed_line(last, to_screen(o.at), Color(1, 1, 1, 0.7), 1.6, 7)
					last = to_screen(o.at)
					draw_circle(last, 4, Color.WHITE, true, -1, true)
			draw_rect(Rect2(p - Vector2(25, 18), Vector2(50, 36)), look.INK, false, 2)
		var box := Rect2(p - Vector2(20, 13), Vector2(40, 26))
		draw_rect(box, Color(0.03, 0.05, 0.08, 0.85))
		signs.unit(self, "rifles" if g.units[0] == "guard" else str(g.units[0]).get_slice(":", 0), box, colour)
		draw_rect(box, colour, false, 2)
	if not hold.is_empty():
		draw_arc(_mouse, 22, 0, TAU, 32, look.ACCENT, 2, true)
	elif _from != Vector2.INF and _drag == "":
		draw_rect(Rect2(_from, _mouse - _from).abs(), look.ACCENT, false, 1.5)
