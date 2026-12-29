extends Node
## Everything around maps that needs the game: which settings a new map can have, the map that a code or
## those settings give, what a map looks like before it is built, and a battle on drawn land.
## What it says to the map window is in docs/map.md. The land itself is the work of `country.gd`.

signal told(message: Dictionary)       # to the map window
signal log_line(text: String)
signal seen(map: Dictionary, survey: Dictionary)      # what a map looks like, for the copies in format/atlas.gd

const NEEDS := {
	"world/front_stage.gd": ["front", "stage"],
	"world/arena.gd": ["next_plan", "is_rivers"],
	"world/desert_river_battle.gd": ["disarm", "prepare"],
	"world/water.gd": ["next_net"],
	"core/load_slices.gd": ["slice_us"],
	"modes/campaign_build.gd": ["slice_us"],
}
## What a map with a size of its own needs besides.
const SIZE_NEEDS := {
	"world/arena.gd": ["half", "town_half", "way", "next_plan"],
	"world/way_field.gd": ["setup"],
	"world/front_stage.gd": ["front", "sector"],
	"world/campaign_front.gd": ["plan_for"],
	"core/match_config.gd": ["campaign_half"],
}
## Settings of a new map: our name, the game's name, its words, and the choices. An empty list of choices is
## a number whose highest value depends on the size of the map.
const SETTINGS := [
	["size", "size", "Size", ["1.1 km", "1.5 km", "2.2 km"], 0],
	["season", "biome", "Season", ["Winter", "Autumn", "Desert"], 0],
	["cities", "cities", "Cities", [], 0],
	["industry", "industrial", "Industrial towns", [], 0],
	["towns", "towns", "Towns", [], 3],
	["rivers", "rivers", "Rivers", [], 1],
	["lakes", "lakes", "Lakes", ["None", "One", "Two"], 1],
	["hills", "high", "Hills", ["None", "Some", "Many"], 1],
	["woods", "woods", "Woods", ["Few", "Some", "Many"], 1],
	["starts", "starts", "Starting places", ["Facing each other", "In opposite corners", "Either"], 0],
	["ground", "ground", "Ground in winter", ["Snow", "Bare and cold"], 0],
	["time", "time", "Time of day", ["Day", "Dusk"], 0],
]
const MOST_SEED := 60466175
const AUTUMN_V2 := 3                    # a fourth season for us, in Defilade 0.1.275 and later. For the game it's a kind of autumn

var field                       # field.gd
var maker:                      # country.gd
	get:
		_make()
		return maker
var map_data                    # map_data.gd, for how much a map may have
var _own_land                   # edit/own_land.gd, see `own_land`
var _load := Callable()
var asks_later := true          # so that the window can show that it is waiting

var _waiting := {}              # kind of question -> the newest one
var _answering := false
var _no_hills := Callable()
var _no_fords := Callable()
var _no_fields := Callable()
var fields:                      # fields.gd, null if there can't be any
	get:
		_make()
		return fields
var only_look := false           # the walk view takes trees off a field in its own way, so that they can come back
var _to_lay := {}                # the fields of the map that is on its way
var _fords:                     # fords.gd, null if there can't be any
	get:
		_make()
		return _fords
var _is_made := false            # see `_make`
var _drawn := {}                # what is to be drawn while a battle is loaded
var _half := 0.0                 # of the map that is on its way, if it has a size of its own
var _on_way := false             # the map is loaded now, and ours didn't take its place yet
var _was := []                  # what is switched while a drawn map is loaded, as it was before
var _left_out := []             # what of a drawn map is too much or too far away


func setup(load_part: Callable, field_, map_data_ = null) -> bool:
	field = field_
	map_data = map_data_
	_load = load_part
	return true


# What draws and builds land, made when somebody first asks for it: nobody needs it before the main menu.
func _make() -> void:
	if _is_made or not _load.is_valid():
		return
	_is_made = true
	var script = _load.call("game/country.gd")
	if not script is GDScript:
		return
	maker = script.new()
	maker.setup(field.script)
	var hills = _load.call("game/hills.gd")
	var relief = _load.call("format/relief.gd")
	if hills is GDScript and relief is GDScript:
		_no_hills = _lost.bind(hills.NEEDS, hills.PARTS)
	if hills is GDScript and relief is GDScript and missing_hills().is_empty():
		maker.hills = hills.new()
		var woods: bool = _lost(hills.WOODS_NEED, {}).is_empty()
		maker.hills.setup(field.script, field.game, woods)
		maker.relief = relief
	var fords = _load.call("game/fords.gd")
	var shape = _load.call("format/fords.gd")
	if fords is GDScript and shape is GDScript:
		_no_fords = _lost.bind(fords.NEEDS, fords.PARTS)
		if missing_fords().is_empty():
			_fords = fords.new()
			_fords.setup(field.script, shape, field.game if _lost(fords.RIDE_NEEDS, {}).is_empty() else Callable())
			maker.ford_maker = shape
	var fields_script = _load.call("game/fields.gd")
	if fields_script is GDScript:
		_no_fields = _lost.bind(fields_script.NEEDS, fields_script.PARTS)
		if missing_fields().is_empty():
			fields = fields_script.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## What is needed and the game doesn't have, to show a map or to build a drawn one. A battle on a map from
## a code does without all of this.
func missing(to_build := false) -> Array:
	return _lost(maker.NEEDS, maker.PARTS) + (field.missing(NEEDS, {}, []) if to_build else [])


## The same for hills. Without them the rest of a drawn map is built all the same.
func missing_hills() -> Array:
	_make()
	return _no_hills.call() if _no_hills.is_valid() else []


## The same for fords. They also need what hills need, because the land goes down to the water.
func missing_fords() -> Array:
	_make()
	return _no_fords.call() if _no_fords.is_valid() else []


## The same for fields.
func missing_fields() -> Array:
	_make()
	return _no_fields.call() if _no_fields.is_valid() else []


## The same for a map with a size of its own.
func missing_size() -> Array:
	return _lost(SIZE_NEEDS, {})


func _lost(needs: Dictionary, parts: Dictionary) -> Array:
	var out: Array = field.missing(needs, {}, [])
	for path in parts:
		var s: GDScript = theirs(path)
		for n in parts[path] if s != null else []:
			if not s.get_script_constant_map().has(n):
				out.append(path + ": " + n)
	return out


# --- Questions from the map window -------------------------------------------------------------------

func hear(message: Dictionary) -> void:
	_waiting[str(message.get("m", ""))] = message
	if _answering:
		return
	_answering = true
	if asks_later:
		await field.tree.process_frame
		await field.tree.process_frame
	while not _waiting.is_empty():
		var kind: String = _waiting.keys()[0]
		var now: Dictionary = _waiting[kind]
		_waiting.erase(kind)
		told.emit(_answer(kind, now))
	_answering = false


func _answer(kind: String, message: Dictionary) -> Dictionary:
	var out := {}
	var lost := missing()
	if not lost.is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
		out = _no("This version of Defilade has changed, and The Scenario Box can't show maps in it yet. An update of the mod is needed.")
	elif kind == "settings":
		out = {"m": "settings", "rows": rows(message.get("settings", {}))}
	elif kind == "look_up":
		out = roll({}, str(message.get("code", "")))
	elif kind == "roll":
		if str(message.get("code", "")) == "" and is_own_size(message.get("settings", {})):
			out = _roll_own(message.settings, message.like if message.get("like") is Dictionary else {})
		else:
			out = roll(message.get("settings", {}), str(message.get("code", "")))
	elif kind == "survey":
		var got := survey(message.get("map", {}))
		out = got if got.has("m") else {"m": "surveyed", "survey": got}
	else:
		out = _no("The map part doesn't know the message \"%s\"." % kind)
	if out.get("survey") is Dictionary:
		seen.emit(message.get("map", {}) if kind == "survey" else {"code": out.code}, out.survey)
	if message.has("ask"):
		out["ask"] = message.ask
	return out


static func _no(text: String) -> Dictionary:
	return {"m": "problem", "text": text}


# --- New maps ----------------------------------------------------------------------------------------

## The choices for a new map. How many towns fit depends on what was chosen already.
func rows(chosen: Dictionary) -> Array:
	var out := []
	if is_own_size(chosen):
		var size := {"name": "size", "text": "Size", "usual": 0, "choices": []}
		for i in SETTINGS[0][3].size():
			size.choices.append({"value": i, "text": SETTINGS[0][3][i]})
		return [map_data.with_own_sizes(size), own_land().row("land", "Land", "own", [["own", "New land"], ["empty", "Empty land"]])] + own_land().rows(chosen.get("land") == "empty")
	var now = _settings(chosen)
	for r in SETTINGS:
		if not _has(now, r):
			continue
		var choices := []
		if r[3].is_empty():
			for i in _most(now, r[1]) + 1:
				choices.append({"value": i, "text": str(i)})
		else:
			for i in r[3].size():
				choices.append({"value": i, "text": r[3][i]})
		if r[0] == "season" and _offers_autumn_v2():
			choices.append({"value": AUTUMN_V2, "text": "Realistic autumn"})
		if choices.size() > 1:
			out.append({"name": r[0], "text": "Mountains" if r[0] == "hills" and maker.is_autumn_v2(now) else r[2], "choices": choices, "usual": r[4]})
			if r[0] == "size" and can_size():
				map_data.with_own_sizes(out[-1])
	return out


## Makes the land for a new map with a size of its own. It is loaded when somebody first asks, because the game's start waits for
## everything in `setup`, and only the editor needs this.
func own_land() -> RefCounted:
	if _own_land == null and can_size():
		var land = _load.call("edit/own_land.gd")
		var checker = _load.call("format/map_check.gd")
		if land is GDScript and checker is GDScript:
			_own_land = land.new()
			_own_land.map_data = map_data
			_own_land.checker = checker.new()
			_own_land.checker.setup(map_data)
	return _own_land


## Can there be maps with a size of their own here?
func can_size() -> bool:
	return map_data != null and _load.is_valid() and missing_size().is_empty()


## Sizes that no code of the game has are numbers of metres from edge to edge.
func is_own_size(chosen: Dictionary) -> bool:
	return (chosen.get("size") is int or chosen.get("size") is float) and chosen.size > SETTINGS[0][3].size() and own_land() != null


## The game lowers what doesn't fit, so ask for a lot and see what is left.
func _most(settings, field: String) -> int:
	var s = settings.duplicate()
	s.set(field, 99)
	s.fit()
	return s.get(field)


## Only one kind of map has lakes by itself, although all of them have the number.
func _has(settings, row: Array) -> bool:
	return row[1] in settings and (row[0] != "lakes" or maker.is_autumn_v2(settings))


func _offers_autumn_v2() -> bool:
	var gen: GDScript = theirs("world/map_gen.gd")
	return gen.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "autumn_v2_offered") and gen.autumn_v2_offered() == true


func _settings(chosen: Dictionary):
	var s = theirs("world/map_gen.gd").Settings.new()
	for r in SETTINGS:
		if r[1] in s:
			var v = chosen.get(r[0], r[4])
			s.set(r[1], int(v) if v is int or v is float else r[4])
	if chosen.get("season") == AUTUMN_V2:
		s.biome = 1
		if _offers_autumn_v2():
			s.autumn_v2 = true
	var dice = chosen.get("dice", 0)
	s.seed = clampi(int(dice), 1, MOST_SEED) if (dice is int or dice is float) and dice > 0 else randi_range(1, MOST_SEED)
	s.fit()
	return s


func _chosen(settings) -> Dictionary:
	var out := {"dice": settings.seed}
	for r in SETTINGS:
		if _has(settings, r):
			out[r[0]] = settings.get(r[1])
	if maker.is_autumn_v2(settings):
		out["season"] = AUTUMN_V2
	return out


## A map from settings, or the one a typed code really gives. The game throws the dice again when a map
## doesn't come out well, so only the code in the answer is the right one to keep.
func roll(chosen: Dictionary, code := "") -> Dictionary:
	var gen: GDScript = theirs("world/map_gen.gd")
	var s = gen.from_code(code.strip_edges().left(60)) if code != "" else _settings(chosen)
	if s == null:
		return _no("Defilade doesn't know the map code \"%s\"." % code.left(40))
	var kept = gen.played(s)
	return {"m": "rolled", "code": kept.code(), "settings": _chosen(kept), "survey": _survey_of(kept, {})}


## A map of another size than the game's own. The code only says which season it is, and all of the land is ours. The game tells
## which houses it would build in the towns. `like` is a land that only gets another season or light.
func _roll_own(chosen: Dictionary, like: Dictionary) -> Dictionary:
	var made: Dictionary = own_land().in_light(like, str(chosen.get("season", "W")), chosen.get("dusk") is int and chosen.dusk == 1) if not like.is_empty() else {}
	if made.is_empty():
		made = own_land().roll(chosen, map_data.size_in_range(int(chosen.size)), randi_range(1, MOST_SEED))
	var s = theirs("world/map_gen.gd").from_code(made.code)
	if s == null:
		return _no("This version of Defilade can't have maps of this size.")
	var kept = theirs("world/map_gen.gd").played(s)
	var across: int = map_data.across_of(made)
	maker.own = {}
	var out := _survey_of(kept, in_order(made.country, [], Callable(), _reach(kept, across)), across)
	out.country = made.country
	out["own"] = true
	return {"m": "rolled", "code": kept.code(), "settings": chosen, "survey": out}


# --- What a map looks like -----------------------------------------------------------------------------

## The survey of `map` from a scenario, or a "problem" message.
func survey(map: Dictionary, sides := []) -> Dictionary:
	var gen: GDScript = theirs("world/map_gen.gd")
	var s = gen.from_code(str(map.get("code", "")))
	if s == null:
		return _no("Defilade doesn't know the map code \"%s\"." % str(map.get("code", "")).left(40))
	var country = map.get("country")
	var across: int = map_data.across_of(map) if map_data != null else 0
	if across > 0 and not _can_draw(s):
		return _no("This kind of map can't have a size of its own: it is one big city.")
	if maker.is_drawn(country):
		if not _can_draw(s):
			return _no("Nothing can be drawn on this kind of map: it is one big city.")
		country = in_order(country, sides, Callable(), _reach(s, across))
		maker.own = map
	else:
		country = {}
	var out := _survey_of(gen.played(s), country, across)
	if across > 0 and map_data.is_all_drawn(map):
		out["own"] = true
	return out


## What the land of the running battle looks like, whoever started it. {} if that can't be told. Takes a moment, so ask once.
func survey_now() -> Dictionary:
	var stage: GDScript = theirs("world/front_stage.gd")
	var gen: GDScript = theirs("world/map_gen.gd")
	if not missing(true).is_empty() or stage.front == null or gen.active == null:
		return {}
	maker.problems = []
	# A map can have a size of its own, and then only the battlefield knows it.
	var arena = field.game().get("arena")
	var usual: float = gen._map_rect_of(stage.front, gen.active).size.x * 0.5
	maker.half = arena.half if is_instance_valid(arena) and absf(arena.half - usual) > 5.0 else 0.0
	var out: Dictionary = maker.survey(stage.front, gen.active)
	out["code"] = gen.active.code()      # it begins with the season, which decides the colours
	return out


## Maps that are one city are made in another way, which leaves no room for ours.
func _can_draw(settings) -> bool:
	return not settings.get("urban") and not settings.get("east") and not settings.get("wild")


func _survey_of(settings, country: Dictionary, across := 0) -> Dictionary:
	var gen: GDScript = theirs("world/map_gen.gd")
	var code: String = settings.code()
	if maker.is_autumn_v2(settings):
		settings = settings.duplicate()         # `draw` changes them
	var front = gen.front_for(settings)
	maker.problems = []
	maker.half = map_data.half_across(across) if across > 0 else 0.0
	if not country.is_empty():
		var was: Array = gen._switches()
		gen._set_switches(settings)
		maker.draw(front, settings, country)
		gen._restore(was)
	var out: Dictionary = maker.survey(front, settings)
	if not country.is_empty():
		out.problems = _left_out + out.problems
	out["code"] = code
	out["game"] = version()
	if across > 0:
		out["across"] = across
	return out


func version() -> String:
	var s: GDScript = theirs("core/build_stamp.gd")
	return str(s.get("VERSION")) if s != null and s.get("VERSION") != null else ""


## How much a map may have of everything, from words.json if it is there.
func _limits() -> Dictionary:
	var out: Dictionary = maker.MOST.duplicate()
	if map_data != null:
		for what in out:
			out[what] = int(map_data.limits.get(what, out[what]))
		out.starts = int(map_data.w.get("starts", [2, out.starts])[1])
	return out


## How far from the middle something may lie on this map.
func _reach(settings, across := 0) -> float:
	if across > 0:
		return map_data.half_across(across) + maker.OUTSIDE
	var halves: Dictionary = map_data.w.get("halves", {}) if map_data != null else {}
	return float(halves.get(settings.code().substr(1, 1), maker.FARTHEST - maker.OUTSIDE)) + maker.OUTSIDE


## Starting places in the order of the scenario's sides, because the game only counts them. Towns get
## the name that is shown, if `say` can look it up.
func in_order(country: Dictionary, sides: Array, say := Callable(), far: float = maker.FARTHEST) -> Dictionary:
	_left_out = []
	var out: Dictionary = maker.usable(country, _limits(), far, _left_out)
	if out.get("starts") is Dictionary:
		var names: Array = out.starts.keys()
		var sorted := {}
		for side in sides:
			for n in names:
				if out.starts[n].get("side") == side:
					sorted[n] = out.starts[n]
		for n in names:
			sorted[n] = out.starts[n]
		out.starts = sorted
	if out.get("towns") is Dictionary:
		for n in out.towns:
			var shown = out.towns[n].get("name", "")
			if shown is String and shown.begins_with("@"):
				shown = say.call(shown) if say.is_valid() else ""
			out.towns[n]["shown"] = str(shown).left(40) if str(shown) != "" else n.capitalize()
	return out


## The players' side is the game's first one, wherever it stands in the scenario (`teams_of` in battle.gd).
static func first_first(sides) -> Array:
	if not sides is Dictionary:
		return []
	var out: Array = sides.keys()
	for n in out:
		if sides[n] is Dictionary and sides[n].get("led_by") is String and sides[n].led_by == "players":
			out.erase(n)
			out.push_front(n)
			break
	return out


# --- A battle on drawn land -----------------------------------------------------------------------------

## Loads the map of a scenario, with what is drawn on it. "" once it is there, otherwise why it isn't.
## Battles and the walk view both start here. `say` looks up a text of the pack. Nothing has to be given
## back: when this returns, everything is switched as it was.
func load_map(scenario: Dictionary, title: String, first := 0, second := 1, say := Callable(), more := [], elsewhere := Callable()) -> String:
	var why := begin(scenario, say)
	if why != "":
		return why
	var loaded: bool = await field.start(str(scenario.map.code), title, first, second, more, elsewhere)
	# On other land than the one that was drawn, nothing would be where it should be.
	if not end() and loaded:
		return "The drawn land of this map couldn't be built."
	return "" if loaded else "The map of this scenario couldn't be loaded."


## Before the map is loaded. "" if all is well, otherwise why it can't be.
## The game makes the land from the code and then waits for a moment. In that moment ours takes its place.
## `ready` if `get_ready` was called in time, because somebody else loads the map.
func begin(scenario: Dictionary, say := Callable(), ready := false) -> String:
	if not ready:
		end()
	var map: Dictionary = scenario.get("map", {})
	var sides = scenario.get("sides")
	var across: int = map_data.across_of(map) if map_data != null else 0
	if not maker.is_drawn(map.get("country")) and across == 0:
		return ""
	var lost := missing(true)
	if not lost.is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
		return "This version of Defilade has changed, and The Scenario Box can't build drawn maps in it yet. An update of the mod is needed."
	if across > 0 and not missing_size().is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(missing_size()))
		return "This version of Defilade has changed, and The Scenario Box can't give a map a size of its own in it yet. An update of the mod is needed."
	var s = theirs("world/map_gen.gd").from_code(str(map.get("code", "")))
	if s == null or not _can_draw(s):
		return "Nothing can be drawn on this kind of map: it is one big city."
	# First, because it forgets what was drawn before.
	if not ready:
		get_ready()
	_drawn = in_order(map.country, first_first(sides), say, _reach(s, across)) if maker.is_drawn(map.get("country")) else {}
	_half = map_data.half_across(across) if across > 0 else 0.0
	_on_way = true
	_to_lay = _drawn.get("fields", {})
	maker.own = map
	field.tree.process_frame.connect(_look)
	return ""


## Before it is known whether the map that is loaded now is a drawn one. `end` puts it back.
func get_ready() -> void:
	end()
	if not missing(true).is_empty():
		return
	var slices: GDScript = theirs("core/load_slices.gd")
	_was = [slices.slice_us, theirs("modes/campaign_build.gd").slice_us]
	# The shortest slices there are, so that the game does wait before it builds.
	slices.slice_us = 1
	theirs("world/front_stage.gd").front = null


func theirs(path: String) -> GDScript:
	return field.script(path)


func _look() -> void:
	var stage: GDScript = theirs("world/front_stage.gd")
	if stage.front == null or not theirs("world/arena.gd").next_plan.is_valid():
		return
	var gen: GDScript = theirs("world/map_gen.gd")
	if gen.active == null:
		return
	var country := _drawn
	_drawn = {}
	_on_way = false
	field.tree.process_frame.disconnect(_look)
	# The load goes on at its usual pace, which the game sets in both places. `end` gives each its own again.
	theirs("core/load_slices.gd").slice_us = _was[0]
	theirs("modes/campaign_build.gd").slice_us = _was[0]
	if maker.is_autumn_v2(gen.active):
		gen.active = gen.active.duplicate()     # the game keeps the settings of a code for the next time
	maker.half = _half
	if not country.is_empty():
		maker.draw(stage.front, gen.active, country)
	else:
		maker.problems = []
		maker.fords = []
		maker.lakes = []
		maker.banks = []
	if _fords != null and not _fords.wait_for(field.game().get("arena"), maker.fords, maker.lakes, maker.banks):
		log_line.emit(_fords.why)
	for p in _left_out + maker.problems:
		log_line.emit("%s: %s" % [p.get("id", p.at), p.text])
	# What the game took from its own land has to come from ours.
	theirs("world/desert_river_battle.gd").disarm()
	theirs("world/water.gd").next_net = []
	var g: Node = field.game()
	stage.stage(g, g.cfg, "onemap", gen.active.seed, 0, 0.0)
	# A code without rivers has told the game by now that this map needs no water. Ours may have some all the same.
	if not theirs("world/water.gd").next_net.is_empty() or not maker.lakes.is_empty():
		g.get("arena").is_rivers = true
	if _half > 0.0:
		_give_size(stage, g)


## Nothing is built yet, so whatever keeps the size gets ours.
func _give_size(stage: GDScript, g: Node) -> void:
	g.cfg.campaign_half = _half
	theirs("world/arena.gd").next_plan = stage.front.plan_for.bind(stage.sector, 0, {}, [], _half)
	var arena = g.get("arena")
	arena.half = _half
	arena.town_half = _half
	arena.way.setup(_half)


## After the map is loaded, or when it can't be. True if the drawn land is what was built.
## Other hills on the map that stands, see `remake` in hills.gd. `survey` is what the land looks like.
func shape(map: Dictionary, survey: Dictionary) -> String:
	var arena = field.game().get("arena") if field.game() != null else null
	if not is_instance_valid(arena):
		return ""
	if maker == null or maker.hills == null or map_data.relief == null:
		return "This version of Defilade can't have hills with smooth sides, so they are left out."
	return "" if await maker.hills.remake(arena, map_data.relief_of(map, survey)) else maker.hills.why


func end() -> bool:
	var good := not _on_way
	_on_way = false
	_drawn = {}
	var lay := _to_lay
	_to_lay = {}
	if good and maker != null and field.game() != null:
		var arena = field.game().get("arena")
		if is_instance_valid(arena) and maker.hills != null:
			maker.hills.raise(arena)
		if is_instance_valid(arena) and not lay.is_empty():
			_lay_fields(arena, lay)
	_let_go()
	return good


func _lay_fields(arena, lay: Dictionary) -> void:
	if fields == null:
		log_line.emit("This version of Defilade can't have drawn fields, so they are left out.")
		return
	if not fields.paint(arena, lay):
		log_line.emit(fields.why)
	if not only_look:
		fields.clear(arena, lay)


func _let_go() -> void:
	if _is_made and _fords != null:
		_fords.let_go()
	if field != null and field.tree.process_frame.is_connected(_look):
		field.tree.process_frame.disconnect(_look)
	if not _was.is_empty():
		theirs("core/load_slices.gd").slice_us = _was[0]
		theirs("modes/campaign_build.gd").slice_us = _was[1]
		_was = []
