extends Node
## Plays one scenario in the game: checks it, loads the ground, places the groups, holds the clock and the
## story engine, carries out its orders, answers its questions, and cleans up. Messages: docs/messages.md.
## What it needs from the game goes through field.gd.

signal told(message: Dictionary)      # to the screens
signal ticked(battle_time: float)     # every step while the battle runs
signal log_line(text: String)

enum Is { IDLE, LOADING, READY, RUNNING, OVER, LEAVING }

const LOOK := 0.5                # seconds of battle between two looks at the orders under way
const NEAR := 30.0               # radius of a place that names none, and how near counts at the points of a path
const APART := 14.0              # metres between the units of a group when they are placed
const STILL := 60.0              # a group that hasn't moved for this long is stuck, if nobody is near to fight
const FIGHT := 200.0
const MOST_STEP := 0.25          # the engine never gets a longer step

var load_part: Callable          # "story/engine.gd" -> script
var words_list := {}
var field
var war
var maps                         # maps.gd: new maps, what a map looks like, and loading one
var land                         # land.gd: what the scenario changes on its map
var types                        # types.gd: the scenario's own unit types
var busy := Callable()           # gives a sentence while something else holds the game, or ""
var is_ := Is.IDLE

var _reader
var _engine
var _s := {}
var _start := {}                 # the message that started this
var _teams := {}                 # side -> team
var _groups := {}                # name -> see _new_group
var _orders := {}                # group -> order under way
var _shells := []                # {id, until}
var _people := {}                # person -> man
var _clock := 0.0
var _look := 0.0
var _begun := false
var _paused := false
var _run := 0                    # rises with every start and every leave, so that a late step of an old one stops


func setup(load_part_: Callable, words_list_: Dictionary, get_game: Callable, tree: SceneTree) -> bool:
	load_part = load_part_
	words_list = words_list_
	var field_script = load_part.call("game/field.gd")
	var war_script = load_part.call("game/war.gd")
	var land_script = load_part.call("game/land.gd")
	var types_script = load_part.call("game/types.gd")
	var data_script = load_part.call("format/map_data.gd")
	var maps_script = load_part.call("game/maps.gd")
	if not (field_script is GDScript and war_script is GDScript and land_script is GDScript and types_script is GDScript and data_script is GDScript and maps_script is GDScript):
		return false
	field = field_script.new()
	field.get_game = get_game
	field.tree = tree
	war = war_script.new()
	var map_data = data_script.new()
	map_data.setup(words_list)
	land = land_script.new()
	land.setup(field, map_data)
	types = types_script.new()
	types.setup(field)
	maps = maps_script.new()
	maps.log_line.connect(log_line.emit)
	add_child(maps)
	return maps.setup(load_part, field, map_data)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## From the screens.
func hear(message: Dictionary) -> void:
	match str(message.get("m", "")):
		"start":
			start(message)
		"begin":
			if is_ == Is.READY:
				_begin()
		"pause":
			if is_ == Is.RUNNING:
				get_tree().paused = message.get("on", true) == true
		"again":
			if is_ in [Is.READY, Is.RUNNING, Is.OVER]:
				_again()
		"leave":
			if is_ in [Is.READY, Is.RUNNING, Is.OVER]:
				_leave(str(message.get("then", "page")))
		"put_back":
			var good: bool = war.put_back()
			var text := "Your saved war is back as it was before the scenario."
			if not war.had_one():
				text = "There was no saved war before this scenario, so there is nothing to put back."
			elif not good:
				text = "Your saved war couldn't be put back. The copy is in %s." % ProjectSettings.globalize_path(war.copies)
			log_line.emit(text)
			told.emit({"m": "war_back", "good": good, "text": text})
		"answer", "skip":
			if _engine != null and is_ == Is.RUNNING:
				_engine.hear(message)


# --- Start -------------------------------------------------------------------------------------

## `message.pack` is the folder of the pack.
func start(message: Dictionary) -> void:
	if is_ != Is.IDLE:
		return
	if busy.is_valid() and busy.call() != "":
		_start = message.duplicate(true)
		return _problem(busy.call())
	is_ = Is.LOADING
	_run += 1
	var run := _run
	_start = message.duplicate(true)
	told.emit({"m": "loading", "part": "checking", "share": 0.0})
	if not _check():
		return
	if not war.remember():
		return _problem("Your saved war couldn't be copied first, so nothing was started.")
	told.emit({"m": "loading", "part": "map", "share": 0.1})
	var words: String = _reader.words(_s.get("title", "")).left(80)
	var why: String = await maps.load_map(_s, words, _faction(0), _faction(1), _reader.words)
	if why != "":
		if run == _run:
			await _give_up(why)
		return
	if run == _run:
		await _set_up(run)


# Everything that can be wrong before the map is loaded.
func _check() -> bool:
	var lost: Array = field.missing()
	if not lost.is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
		_problem("This version of Defilade has changed, and The Scenario Box can't start battles in it yet. An update of the mod is needed.")
		return false
	if not field.menu_is_up():
		_problem("A scenario can only be started from the main menu.")
		return false
	_reader = load_part.call("format/reader.gd").new()
	_reader.words_list = words_list
	_reader.absent = _start.get("absent", [])
	var checker = load_part.call("format/checker.gd").new()
	var good: bool = _reader.open(str(_start.get("pack", "")))
	if good:
		checker.setup(_reader, load_part)
		checker.check()
	else:
		checker.r = _reader
	if not good or checker.errors() > 0:
		_problem("This scenario has mistakes, so it can't be played.", _reader.found)
		return false
	_s = _reader.for_play(str(_start.get("scenario", "")), str(_start.get("campaign", "")))
	if _s.is_empty():
		_problem("There is no scenario called \"%s\" in this pack." % str(_start.get("scenario", "")))
		return false
	if not field.knows_code(str(_s.map.code)):
		_problem("This version of Defilade doesn't know the map code of this scenario: %s" % str(_s.map.code).left(40))
		return false
	if land.has_work(_s.map):
		lost = land.missing()
		if not lost.is_empty():
			log_line.emit("Missing in this version of the game: " + ", ".join(lost))
			_problem("This scenario changes its map, and this version of Defilade has changed, so The Scenario Box can't do that. An update of the mod is needed.")
			return false
	if types.used(_s):
		lost = types.missing()
		if not lost.is_empty():
			log_line.emit("Missing in this version of the game: " + ", ".join(lost))
			_problem("This scenario has unit types of its own, and this version of Defilade has changed, so The Scenario Box can't make them. An update of the mod is needed.")
			return false
	if "bases" in _s.get("needs", []):
		_problem("This scenario needs bases and buying, and The Scenario Box can't do that yet.")
		return false
	_teams = teams_of(_s.sides)
	if _s.sides.size() > 2:
		_problem("This scenario has more than two sides, and The Scenario Box can't do that yet.")
		return false
	return true


## Which of the game's two sides each side of a scenario is. The first that players lead is the first.
static func teams_of(sides: Dictionary) -> Dictionary:
	var teams := {}
	for side in sides:
		if sides[side].get("led_by") == "players" and not 0 in teams.values():
			teams[side] = 0
	for side in sides:
		if not teams.has(side):
			teams[side] = 1 if teams.values().has(0) else 0
	return teams


# "west" and "east" look like it. Other names get what is left.
func _faction(team: int) -> int:
	var name_: String = ""
	for side in _teams:
		if _teams[side] == team:
			name_ = side
	if name_ in ["west", "east"]:
		return ["west", "east"].find(name_)
	for side in _teams:
		if side in ["west", "east"]:
			return 1 - ["west", "east"].find(side)
	return team


# From empty ground to "ready".
func _set_up(run: int) -> void:
	told.emit({"m": "loading", "part": "works", "share": 0.6})
	var changed: Array = await land.lay(_s.map, _teams, func(share): told.emit({"m": "loading", "part": "works", "share": 0.6 + 0.2 * share}))
	if run != _run:
		return
	if not field.is_open():
		return _gone()
	# The mission goes on without what couldn't be built. The maker reads here what is missing.
	for x in changed:
		if x.why != "":
			log_line.emit("map.%s: %s" % [x.id, x.why])
	told.emit({"m": "loading", "part": "placing", "share": 0.8})
	types.forget()
	_groups = {}
	_orders = {}
	_shells = []
	_people = {}
	_begun = false
	_paused = false
	_look = 0.0
	for n in _s.get("groups", {}):
		_groups[n] = _new_group(n)
	var short := []
	for n in _in_order():
		if _s.groups[n].get("waits", false) != true:
			if not _place(n):
				short.append(n)
			await get_tree().process_frame
			if run != _run:
				return
			if not field.is_open():
				return _gone()
	if "fog" in _s.get("needs", []):
		field.fog_on()
	_engine = load_part.call("story/engine.gd").new()
	_engine.setup(_s, self, _engine_start())
	_engine.hear({"m": "placed", "missing": short})
	if not short.is_empty():
		log_line.emit("Not everyone found room: " + ", ".join(short))
	is_ = Is.READY
	told.emit({"m": "ready"})


func _engine_start() -> Dictionary:
	var out := {"seed": int(_start.get("seed", randi() % 1000000)), "stage": str(_start.get("stage", "")),
		"remember": _start.get("remember", {}), "test": _start.get("test", false) == true, "seats": {}}
	var seat := str(_start.get("seat", ""))
	if _s.get("seats", {}).has(seat):
		out.seats[seat] = "player"
	return out


func _begin() -> void:
	if not field.begin():
		await _give_up("The battle couldn't be started.")
		return
	_begun = true
	_clock = field.clock()
	is_ = Is.RUNNING


# --- Groups ------------------------------------------------------------------------------------

func _new_group(n: String) -> Dictionary:
	return {"side": _s.groups[n].side, "team": _teams[_s.groups[n].side], "men": [], "vehicles": [], "men_at_start": 0, "vehicles_at_start": 0,
		"owner": "", "general": null, "sent": false}


# Groups others ride in come first.
func _in_order() -> Array:
	var all: Array = _s.get("groups", {}).keys()
	return all.filter(func(n): return not _s.groups[n].has("rides")) + all.filter(func(n): return _s.groups[n].has("rides"))


func _units(n: String) -> Array:
	return _groups[n].men + _groups[n].vehicles if _groups.has(n) else []


# False if somebody found no room.
func _place(n: String) -> bool:
	var g: Dictionary = _groups[n]
	var at := _spot(_s.groups[n].get("at", _s.groups[n].get("rides", "")), true)
	if _s.groups[n].has("rides") and not _s.groups[n].has("at"):
		at = field.middle(_units(_s.groups[n].rides))
	var wanted := 0
	var i := 0
	for unit in _s.groups[n].get("units", []):
		var kind := String(unit).get_slice(":", 0)
		var type: Dictionary = _s.get("unit_types", {}).get(kind, {})
		kind = type.get("unit", kind)
		var count := int(String(unit).get_slice(":", 1)) if String(unit).contains(":") else 0
		if words_list.get("units", {}).get(kind, {}).get("vehicle", false):
			for k in maxi(1, count):
				wanted += 1
				var made: Array = field.place_vehicle(g.team, kind, at + _beside(i), str(type.get("with", {}).get("model", "")).to_upper())
				if not type.is_empty():
					types.give(made, type)
				g.vehicles.append_array(made)
				i += 1
		else:
			for kinds in field.squads_for(kind, count, types.kinds(type)):
				wanted += kinds.size()
				if type.is_empty():
					g.men.append_array(field.place_squad(g.team, kinds, at + _beside(i)))
				else:
					var made: Array = types.dressed(type, g.team, field.place_squad.bind(g.team, kinds, at + _beside(i)))
					types.give(made, type)
					g.men.append_array(made)
				i += 1
	for u in _units(n):
		u.set_meta(&"scenario_group", n)
	var free: Array = g.men.duplicate()
	for person in _s.groups[n].get("people", []):
		if free.is_empty():
			break
		_people[person] = free.pop_front()
		if _s.get("people", {}).get(person, {}).get("if_dead") == "protected":
			field.protect(_people[person], true)
	g.sent = true
	g.men_at_start = _men(n)
	g.vehicles_at_start = g.vehicles.size()
	if _s.groups[n].has("rides"):
		field.board(g.men, _groups[_s.groups[n].rides].vehicles, true)
	return _units(n).size() >= wanted


# Places in a spiral, so that the first unit stands on the spot and the others close around it.
static func _beside(i: int) -> Vector3:
	var away := Vector2.from_angle(i * 2.39996) * APART * sqrt(i)
	return Vector3(away.x, 0.0, away.y)


func _spot(place: String, first := false) -> Vector3:
	var p: Dictionary = _s.places.get(place, {})
	var at: Array = p.get("at", (p.path[0] if first else p.path[-1]) if p.has("path") else [0, 0])
	return Vector3(at[0], 0.0, at[1])


func _radius(place: String) -> float:
	return maxf(4.0, float(_s.places.get(place, {}).get("radius", NEAR)))


func _is_in(u, place: String) -> bool:
	return _s.places.get(place, {}).has("at") and field.flat(u.global_position).distance_to(field.flat(_spot(place))) <= _radius(place)


func _men(n: String) -> int:
	return _count(field.able(_units(n)))


# Men, with the crews of vehicles.
func _count(units: Array) -> int:
	var sum := 0
	for u in units:
		sum += 1 if field.is_man(u) else field.crew_of(u)
	return sum


# --- Facts: what the engine asks ---------------------------------------------------------------

func group(n: String):
	if not _groups.has(n):
		return null
	var g: Dictionary = _groups[n]
	return {"men": _men(n), "vehicles": field.able(g.vehicles).size(), "men_at_start": g.men_at_start, "vehicles_at_start": g.vehicles_at_start}


func inside(n: String, place: String):
	if not _groups.has(n):
		return null
	var here: Array = field.able(_units(n)).filter(_is_in.bind(place))
	return here.size() if _s.groups[n].get("counted_in") == "vehicles" else _count(here)


func side_inside(side: String, place: String):
	var sum := 0
	for n in _groups:
		if _groups[n].side == side:
			sum += _count(field.able(_units(n)).filter(_is_in.bind(place)))
	return sum


func person(n: String) -> String:
	if not _people.has(n):
		return "away"
	var man = _people[n]
	if not is_instance_valid(man) or man.dead:
		return "dead"
	return "wounded" if man.downed else "well"


## Asked by the screens: where to look. Height is that of the unit, or 0.
func where(what: String, n: String):
	var at = null
	match what:
		"place":
			if _s.get("places", {}).has(n):
				at = _spot(n)
		"group":
			if not field.able(_units(n)).is_empty():
				at = field.middle(_units(n))
		"person":
			if _people.has(n) and is_instance_valid(_people[n]):
				at = _people[n].global_position
	return [at.x, at.y, at.z] if at != null else null


# --- The clock ---------------------------------------------------------------------------------

func _process(_seconds: float) -> void:
	if not is_ in [Is.READY, Is.RUNNING, Is.OVER]:
		return
	if not field.is_open():
		return _gone()
	if is_ == Is.READY:
		return
	if get_tree().paused != _paused:
		_paused = get_tree().paused
		told.emit({"m": "paused", "on": _paused})
	var now: float = field.clock()
	if now < _clock:           # somebody began this battle anew through the game's own menu
		return _gone()
	var passed := now - _clock
	_clock = now
	if passed <= 0.0 or is_ == Is.OVER:
		return
	field.step()
	field.only_select(_may_lead)
	_look -= passed
	if _look <= 0.0:
		_look = LOOK
		types.keep()
		_follow_orders()
	while passed > 0.0 and is_ == Is.RUNNING:
		_engine.tick(minf(passed, MOST_STEP))
		passed -= MOST_STEP
		for message in _engine.for_game():
			_carry_out(message)
		for message in _engine.for_screens():
			_pass_on(message)
	ticked.emit(now)


func _pass_on(message: Dictionary) -> void:
	if message.get("m") == "end" and war.can_put_back():
		message = message.duplicate()
		message["warning"] = "Your saved war isn't what it was before this scenario. You can have the copy back."
	told.emit(message)


func _may_lead(u) -> bool:
	var n = u.get_meta(&"scenario_group", "")
	return not _groups.has(n) or _groups[n].owner == "player"


# --- Orders ------------------------------------------------------------------------------------

func _carry_out(message: Dictionary) -> void:
	var n := str(message.get("group", ""))
	var id := int(message.get("id", -1))
	if message.has("group") and not _groups.has(n):
		return _failed(id, "unknown", "There is no group called \"%s\"." % n)
	match str(message.get("m", "")):
		"send":
			_send(n, id)
		"order":
			_order(n, message)
		"owner":
			_set_owner(n, str(message.get("who", "story")), str(message.get("place", "")))
			_done(id)
		"remove":
			_drop_order(n, "group_gone")
			_take_from_ai(n)
			field.remove(_units(n))
			for p in _s.groups[n].get("people", []):
				_people.erase(p)
			_groups[n] = _new_group(n)
			_done(id)
		"explode":
			field.explode(_spot(message.place), message.get("size", "medium"))
			_done(id)
		"fire":
			var last: float = field.shell(_spot(message.place), _radius(message.place), message.get("size", "medium"), float(message.get("seconds", 20.0)))
			_shells.append({"id": id, "until": last})
		"smoke":
			field.smoke(_spot(message.place), _radius(message.place))
			_shells.append({"id": id, "until": _clock + float(message.get("seconds", 0.0))})
		"end":
			_done(id)
			_over(message)
		var other:
			log_line.emit("The story engine sent something unknown: %s" % other)
			_failed(id, "unknown", "")


func _done(id: int) -> void:
	_engine.hear({"m": "done", "id": id})


func _failed(id: int, why: String, text := "") -> void:
	_engine.hear({"m": "failed", "id": id, "why": why, "text": text})


func _send(n: String, id: int) -> void:
	if _groups[n].sent:
		_drop_order(n, "replaced")
		_take_from_ai(n)
		_groups[n] = _new_group(n)
	var all := _place(n)
	if field.able(_units(n)).is_empty():
		return _failed(id, "no_room", "Nobody of \"%s\" could be placed." % n)
	if not all:
		log_line.emit("Not all of \"%s\" found room." % n)
	_done(id)


func _set_owner(n: String, who: String, place: String) -> void:
	var g: Dictionary = _groups[n]
	if g.owner == "frozen" and who != "frozen":
		field.hold_still(_units(n), false)
	if who != "ai":
		_take_from_ai(n)
	var had: String = g.owner
	g.owner = who
	match who:
		"ai":
			_drop_order(n, "replaced")
			_give_to_ai(n, _spot(place) if place != "" else _enemies_of(n))
		"frozen":
			_drop_order(n, "replaced")
			field.stay(_units(n))
			field.hold_still(_units(n), true)
		_:
			if had != who:
				_drop_order(n, "replaced")
				if had in ["ai", "frozen"]:
					field.stay(_units(n))


func _give_to_ai(n: String, at: Vector3) -> void:
	_take_from_ai(n)
	if not field.able(_units(n)).is_empty():
		_groups[n].general = field.to_ai(_units(n), _groups[n].team, at)


func _take_from_ai(n: String) -> void:
	if _groups[n].general != null:
		field.from_ai(_groups[n].general, _units(n), _groups[n].team)
		_groups[n].general = null


# Where the nearest enemies are. Without any, where the group is.
func _enemies_of(n: String) -> Vector3:
	var at: Vector3 = field.middle(_units(n))
	var best := at
	var near := INF
	for other in _groups:
		if _groups[other].team != _groups[n].team and not field.able(_units(other)).is_empty():
			var there: Vector3 = field.middle(_units(other))
			if at.distance_to(there) < near:
				near = at.distance_to(there)
				best = there
	return best


func _order(n: String, message: Dictionary) -> void:
	_drop_order(n, "replaced")
	var what := str(message.get("do", ""))
	var o := {"id": int(message.id), "do": what, "place": str(message.get("place", "")), "vehicle": str(message.get("vehicle", "")), "way": [], "leg": 0,
		"left": INF, "since": _clock, "again": false, "out_first": false}
	var on: Array = field.able(_units(n))
	if on.is_empty():
		return _failed(o.id, "group_gone", "")
	if what == "ride" and (not _groups.has(o.vehicle) or field.able(_groups[o.vehicle].vehicles).is_empty()):
		return _failed(o.id, "no_room", "The vehicle isn't there.")
	if message.has("along"):
		for p in _s.places[message.along].path:
			o.way.append(Vector3(p[0], 0.0, p[1]))
		# Begin with the point after the nearest one, instead of walking back to the start.
		var here: Vector3 = field.middle(on)
		for i in o.way.size():
			if here.distance_to(o.way[i]) < here.distance_to(o.way[o.leg]):
				o.leg = i
		o.leg = mini(o.leg + (1 if here.distance_to(o.way[o.leg]) < NEAR else 0), o.way.size() - 1)
	elif o.place != "":
		o.way = [_spot(o.place)]
	# The AI goes on leading a group it has, with a new aim. What it can't do is done for it.
	if _groups[n].owner == "ai" and not what in ["move", "attack", "hold"]:
		_set_owner(n, "story", "")
	if _groups[n].owner == "frozen":
		_set_owner(n, "story", "")
	_orders[n] = o
	o.out_first = what != "ride" and what != "unload" and not field.aboard(_groups[n].men).is_empty()
	_give(n, o)


# Gives the order for the leg that is next, or once more.
func _give(n: String, o: Dictionary) -> void:
	if o.out_first or o["do"] == "unload":
		return field.climb_out(_groups[n].men)
	if o["do"] == "ride":
		if field.board(_groups[n].men, _groups[o.vehicle].vehicles) == 0:
			_orders.erase(n)
			_failed(o.id, "no_room", "")
		return
	var at: Vector3 = o.way[o.leg]
	if _groups[n].owner == "ai":
		return _give_to_ai(n, at)
	var how: String = {"attack": "ASSAULT", "withdraw": "WITHDRAW"}.get(o["do"], "MOVE")
	field.go(_units(n), how, at)


func _drop_order(n: String, why: String) -> void:
	if _orders.has(n):
		var id: int = _orders[n].id
		_orders.erase(n)
		_failed(id, why, "")


func _follow_orders() -> void:
	for x in _shells.filter(func(x): return _clock >= x.until):
		_shells.erase(x)
		_done(x.id)
	for n in _orders.keys():
		_follow(n, _orders[n])


func _follow(n: String, o: Dictionary) -> void:
	var on: Array = field.able(_units(n))
	if on.is_empty():
		return _drop_order(n, "group_gone")
	var riding: int = field.aboard(_groups[n].men).size()
	if o.out_first:
		if riding == 0:
			o.out_first = false
			_give(n, o)
		elif _clock - o.since > STILL:
			_drop_order(n, "stuck")
		return
	if o["do"] in ["ride", "unload"]:
		var men: int = field.able(_groups[n].men).size()
		if riding == (men if o["do"] == "ride" else 0):
			_finish(n, o)
		elif o["do"] == "ride" and field.able(_groups[o.vehicle].vehicles).is_empty():
			_drop_order(n, "no_room")
		elif _clock - o.since > STILL * (2.0 if o.again else 1.0):
			if o.again:
				_drop_order(n, "stuck")
			else:
				o.again = true
				_give(n, o)
		return
	var last: bool = o.leg == o.way.size() - 1
	var at: Vector3 = o.way[o.leg]
	var reach := _radius(o.place) if last and o.place != "" else NEAR
	var there := on.filter(func(u): return field.flat(u.global_position).distance_to(field.flat(at)) <= reach).size()
	if there * 2 > on.size():
		if not last:
			o.leg += 1
			o.since = _clock
			o.left = INF
			_give(n, o)
		elif o["do"] != "attack" or not _enemy_in(n, o.place):
			_finish(n, o)
		return
	var left: float = field.flat(field.middle(on)).distance_to(field.flat(at))
	if left < o.left - 5.0 or _enemy_near(n, on):
		o.left = minf(o.left, left)
		o.since = _clock
	elif _clock - o.since > STILL:
		if o.again:
			return _drop_order(n, "stuck")
		o.again = true
		o.since = _clock
		_give(n, o)


func _finish(n: String, o: Dictionary) -> void:
	_orders.erase(n)
	if _groups[n].owner == "story" and not o["do"] in ["ride", "unload"]:
		field.stay(_units(n))
	_done(o.id)


func _enemy_in(n: String, place: String) -> bool:
	return _s.sides.keys().any(func(side): return _teams[side] != _groups[n].team and side_inside(side, place) > 0)


func _enemy_near(n: String, on: Array) -> bool:
	var at: Vector3 = field.middle(on)
	for other in _groups:
		if _groups[other].team != _groups[n].team:
			for u in field.able(_units(other)):
				if at.distance_to(u.global_position) < FIGHT:
					return true
	return false


# --- End ---------------------------------------------------------------------------------------

func _over(message: Dictionary) -> void:
	is_ = Is.OVER
	var ours: bool = message.get("result") == "won"
	field.stop(0 if ours else 1, "The scenario is over")


# The same scenario from the start, on the ground that is already there.
func _again() -> void:
	is_ = Is.LOADING
	_run += 1
	var run := _run
	get_tree().paused = false
	_let_go_of_engine()
	told.emit({"m": "left", "then": "again"})
	await field.clear()
	if run != _run:
		return
	if not field.is_open():
		return _gone()
	await _set_up(run)


func _leave(then: String) -> void:
	is_ = Is.LEAVING
	_run += 1
	get_tree().paused = false
	_let_go_of_engine()
	land.give_back()
	field.leave()
	await _wait_for_menu()
	_all_left(then)


# The player left through the game's own menu, or the game ended the battle.
func _gone() -> void:
	if is_ in [Is.IDLE, Is.LEAVING]:
		return
	is_ = Is.LEAVING
	_run += 1
	log_line.emit("The battle was ended from outside.")
	_let_go_of_engine()
	land.give_back()
	field.give_back()
	await _wait_for_menu()
	_all_left("menu")


func _wait_for_menu() -> void:
	for i in 600:
		if field.menu_is_up():
			return
		await get_tree().process_frame


func _all_left(then: String) -> void:
	types.forget()
	_groups = {}
	_orders = {}
	_people = {}
	_shells = []
	is_ = Is.IDLE
	var message := {"m": "left", "then": then}
	if war.can_put_back():
		message["warning"] = "Your saved war isn't what it was before this scenario. A copy is in %s." % ProjectSettings.globalize_path(war.copies)
		log_line.emit(message.warning)
	elif not war.unchanged():
		# No warning: the screens offer the copy with one, and there is none.
		log_line.emit("There was no saved war before this scenario, and now there is one. It was left alone.")
	told.emit(message)


func _let_go_of_engine() -> void:
	if _engine != null:
		_engine.let_go()
	_engine = null


# Something went wrong after the map was on its way: back to the menu first, then say why.
func _give_up(text: String) -> void:
	is_ = Is.LEAVING
	_run += 1
	_let_go_of_engine()
	land.give_back()
	field.leave()
	await _wait_for_menu()
	_problem(text)


func _problem(text: String, found := []) -> void:
	is_ = Is.IDLE
	_run += 1
	log_line.emit(text)
	told.emit({"m": "problem", "text": text, "found": found, "pack": _start.get("pack", ""), "scenario": _start.get("scenario", "")})
