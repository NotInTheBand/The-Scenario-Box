extends Node
## Plays one scenario in the game: checks it, loads the ground, places the groups, holds the clock and the
## story engine, carries out its orders, answers its questions, and cleans up. Messages: docs/messages.md.
## What it needs from the game goes through field.gd.

signal told(message: Dictionary)      # to the screens
signal ticked(battle_time: float)     # every step while the battle runs
signal log_line(text: String)
signal player_ordered(group: String)       # a player gave this group an order of their own
signal player_refused(group: String)       # somebody gave an order to a group that isn't theirs, and it was put back
signal reins_changed                       # who may lead what isn't what it was

enum Is { IDLE, LOADING, READY, RUNNING, OVER, LEAVING, APART }      # APART: it runs in a second program, and we hand on what is said

const MUSIC := ["music", "next_track", "music_loudness"]      # messages for music.gd
const LOOK := 0.5                # seconds of battle between two looks at the orders under way
const STANDS := 3.0              # seconds without coming nearer after which somebody has arrived at a point
const NEAR := 30.0               # radius of a place that names none, and how near counts at the points of a path
const APART := 14.0              # metres between the units of a group when they are placed
const STILL := 60.0              # a group that hasn't moved for this long is stuck, if nobody is near to fight
const FIGHT := 200.0
const LONG_FIGHT := 240.0        # and with somebody near, it is stuck after this long, told once more, and given up after half of it
const STANDOFF := 90.0           # an attack whose place both sides hold is told once more after this long without a loss, then given up
const CHASE := 900.0             # the most for a fight inside the place, and for following one that moves without ever coming nearer than before
const ALMOST := 12.0             # metres short of its point at which a group that comes no nearer counts as there. Men who shoot spread out
const HALTED := 30.0             # an attack that has gained no ground for this long goes on man by man
const MOST_STEP := 0.25          # the engine never gets a longer step
const AWAY := 15.0               # a place that moves is followed when it is this far from where the group was sent
const FOLLOW := 3.0              # and at most this often
const PRESS := 12.0              # an attack that came to a halt goes on after this long, and so do vehicles that stopped
const SEARCH := 45.0             # seconds of looking around, if the scenario says nothing else
const ROUND := [15.0, 25.0]      # how far from the place the points of a search are
const PAUSE := 5.0               # seconds at each of them
const GUNS := 3.0                # so often whoever holds a place looks for a gun there that nobody has
const LISTEN := 0.25             # a group is asked this often whether a player gave it an order
const LISTENING := 100           # microseconds for that in one tick
const MOST_FIRES := 100          # artillery and smoke under way at once, and explosions in one second. More would only stop the game
const FOLLOWING := 200           # microseconds for following orders in one tick. The rest waits for the next tick
## What a save says about each group, see `_story`. Never who is in it: the men and vehicles come with the battle.
const HIDING := 25.0             # seconds until somebody who lies in wait should be hidden
const BACK := 15.0               # seconds between two looks for those who have strayed from where their group stays
const COMING := 100.0            # and so long the last of those who pull back may take after the others are there
const HOME := 20.0               # so far from there everybody may be
const IN_SIGHT := 60.0           # metres from the middle of the view at which somebody is still seen
const HIDE_TRIES := 2            # and so often those who aren't look for another spot
const OF_GROUP := ["men_at_start", "vehicles_at_start", "owner", "seat", "players", "aim", "seated", "sent", "lent", "quiet"]
const NOTE_AFTER := 0.3          # real seconds after the last change from above in a pause
## What an order under way always has, see `_order`.
const ORDER := {"id": TYPE_INT, "do": TYPE_STRING, "place": TYPE_STRING, "vehicle": TYPE_STRING, "way": TYPE_ARRAY, "leg": TYPE_INT, "left": TYPE_FLOAT,
	"since": TYPE_FLOAT, "again": TYPE_BOOL, "out_first": TYPE_BOOL, "look": TYPE_FLOAT, "radius": TYPE_FLOAT, "moves": TYPE_BOOL, "given": TYPE_FLOAT,
	"answered": TYPE_BOOL, "stands": TYPE_BOOL, "until": TYPE_FLOAT, "seconds": TYPE_FLOAT, "back": TYPE_BOOL, "pressed": TYPE_FLOAT, "rounds": TYPE_INT, "quiet": TYPE_BOOL}
## Words that need watch.gd or people.gd. Without them an update of the game doesn't matter.
const WATCH_WORDS := ["notices", "shot_at", "captured", "warn", "seen_by"]
const SUPPLY_WORDS := ["low_ammo", "resupply", "revive"]
const BUILDING_WORDS := ["ruined", "collapse"]
const MINE_WORDS := ["lay_mines"]
const PUT_WORDS := ["put"]
const MOST_FAR := 256 * 1024         # letters that a mod may take along to the next map, if they have to go over the line to the window first
const MOST_WAITED := 40            # triggers that never ran of which the maker hears why
const PEOPLE_WORDS := ["skill", "temper", "leader", "protected", "sign", "protect", "surrender", "kill"]

var load_part: Callable          # "story/engine.gd" -> script
var words_list := {}
var field
var war
var maps                         # maps.gd: new maps, what a map looks like, and loading one
var land                         # land.gd: what the scenario changes on its map
var supplies                      # supplies.gd: ammunition, and helping up the wounded
var buildings                    # buildings.gd: whether they stand, and bringing them down
var mines                        # minefields.gd: mines that are laid during the battle
var hand                         # hand_of_host.gd: sets a group down somewhere else
var noticing                      # watch.gd: who noticed whom
var people                       # people.gd: those with a name
var _level := {}                 # what the difficulty changes: {"ours": {field: percent}, "theirs": {...}}
var _mines_lost := false         # it lays mines, but this version of the game doesn't allow it. The rest is played
var _level_lost := false         # it should, but this version of the game doesn't allow it
var speak: Callable              # lets a reader speak the player's language
var reins                        # reins.gd: whether a player gave an order, and who may
var shades                       # shades.gd: another colour for units that the player can't lead
var types                        # types.gd: the scenario's own unit types
var busy := Callable()           # gives a sentence while something else holds the game, or ""
var wants_second := Callable()   # whether the player wants a battle in a program of its own. Without it: no
var second:                      # second.gd, made when somebody first asks for it
	get:
		if second == null and load_part.is_valid():
			second = load_part.call("game/second.gd").new()
			second.field = field
		return second
var joining := Callable()        # gives online/joining.gd, which begins the way between windows and battle, or null
var _is_second := false          # this is that program
var _far: Node                   # second_window.gd, once a battle ran in a second program
var _then := ""                  # what comes after leaving it
var _more_to_play := {}          # a start that comes after leaving it
var match_begins := Callable()       # with others: () -> second_match.gd for a battle in a second program, from online.gd
var _match                           # the last one of these
var others_in := Callable()      # with others: whether everybody is in, or nobody waits any longer
var others_lost := Callable()    # with others: why nobody can come in any more, or ""
var saves                        # saves.gd: the story as a text, and where our saves are
var companions                   # companions.gd: other mods that play along
var pack_of := Callable()        # for a save that the player loads on the game's own page: story -> {pack, reader, id} or {text}
var music_began := Callable()    # (name) -> seconds: how long a piece of music has gone on from the briefing
var said_so_far := Callable()    # what the pause shows of the talks, to be saved along
var alone_begins := Callable()   # (scenario) and, on every way out, `alone_ends`: a battle that nobody else is in, before other mods hear of it
var alone_ends := Callable()
var above := Callable()          # what Gods Eye View has to remember of this battle, to be saved along. {} if it wasn't used
var is_ := Is.IDLE
var brings := Callable()         # side -> whether the host of Gods Eye View took its people away and can still bring others
var before_going := Callable()   # men and vehicles that are about to be taken away. Whoever only rides along gets out
var brought := {}                # group -> what puts its men and vehicles into its entry when it is sent, instead of "units"
var report := {}                 # what the story engine says about the last battle: how it ended, what never ran

var _reader
var _engine
var _s := {}
var _written := {}               # the scenario as its maker wrote it. In Gods Eye View the host changes only this battle's own copy
var _start := {}                 # the message that started this
var _teams := {}                 # side -> team
var _groups := {}                # name -> see _new_group
var _orders := {}                # group -> order under way
var _gunners := {}               # group -> {"at", "radius", "next"}: who holds a place and mans the guns there
var _next_slip := 0.0            # when to look next whether somebody slips out of his hide
var _last_steps := {}            # group -> {"at", "left", "since"}: there as far as the story is concerned, and still going to the exact point
var _shells := []                # {id, until}
var _booms := [0.0, 0]           # explosions: since when they are counted, and how many
var _people := {}                # person -> man
var _were := {}                  # group or person -> [where they were, when that was, whether anybody could still fight]
var _music_since := {}           # battle time -> the computer's clock, in ms, when music was asked for then
var _around := []                # groups and people whom a place goes along with
var _told := {}                  # group -> {at, was}: when it was last looked at for orders of a player, and what there was
var _heard_last := -1              # the group that was looked at last
var _seats := []                 # who came or went before the engine was there
var _clock := 0.0
var _sounds_moved := 0.0        # when it was last told where moving sounds are
var _look := 0.0
var _begun := false
var _paused := false
var _adopted := false            # a skirmish that we didn't start
var _next_look := 0.0            # for whoever came into it since
var _to_fall := []               # places whose buildings the story brings down or asks about, and blanks of own steps
var _loaded := false             # this battle was loaded, so its ground isn't as the map code makes it
var _given := {}                 # after loading: ids of orders that are under way already
var _hearing := false            # the game loads a saved battle
var _loads := false              # because we asked for it
var _held = null                 # while the player's own loading goes on: why the story can't, told once it is over
var _saving := false
var _noted := {}                 # the save in notes from which this battle goes on
var _windows := {}                # what the windows of other mods had kept for the last save (`window_parts` in companions.gd)
var _note_in := 0.0              # real seconds until the story is noted anew, because the host changed something in a pause. 0: it's up to date
var _keys                        # aside.gd: the game's own keys rest while the briefing is read
var _run := 0                    # rises with every start and every leave, so that a late step of an old one stops


func setup(load_part_: Callable, words_list_: Dictionary, get_game: Callable, tree: SceneTree) -> bool:
	load_part = load_part_
	words_list = words_list_
	var field_script = load_part.call("game/field.gd")
	var war_script = load_part.call("game/war.gd")
	var land_script = load_part.call("game/land.gd")
	var houses_script = load_part.call("game/houses.gd")
	var props_script = load_part.call("game/props.gd")
	var types_script = load_part.call("game/types.gd")
	var data_script = load_part.call("format/map_data.gd")
	var maps_script = load_part.call("game/maps.gd")
	var watch_script = load_part.call("game/watch.gd")
	var people_script = load_part.call("game/people.gd")
	var supplies_script = load_part.call("game/supplies.gd")
	var buildings_script = load_part.call("game/buildings.gd")
	var mines_script = load_part.call("game/minefields.gd")
	var hand_script = load_part.call("game/hand_of_host.gd")
	var reins_script = load_part.call("game/reins.gd")
	var shades_script = load_part.call("game/shades.gd")
	var saves_script = load_part.call("format/saves.gd")
	var keys_script = load_part.call("game/aside.gd")
	var companions_script = load_part.call("game/companions.gd")
	if not [companions_script, keys_script, field_script, war_script, land_script, houses_script, props_script, data_script, maps_script, watch_script, types_script, people_script, reins_script, shades_script, supplies_script, buildings_script, mines_script, hand_script, saves_script].all(func(x): return x is GDScript):
		return false
	_keys = keys_script.new()
	saves = saves_script.new()
	saves.load_part = load_part
	companions = companions_script.new()
	companions.setup(self)
	companions.log_line = log_line.emit
	field = field_script.new()
	field.get_game = get_game
	field.tree = tree
	war = war_script.new()
	noticing = watch_script.new()
	noticing.setup(field)
	noticing.place = _area
	noticing.counts = func(what, n): return group(n) if what == "group" else person(n)
	noticing.by_vehicles = func(n): return _s.groups[n].get("counted_in") == "vehicles"
	noticing.changed = func(i): _engine.hear({"m": "changed", "watch": i})
	supplies = supplies_script.new()
	supplies.setup(field)
	noticing.noises = _noises
	noticing.is_low = func(men): return supplies.works and supplies.is_low(men)
	buildings = buildings_script.new()
	buildings.setup(field)
	mines = mines_script.new()
	mines.setup(field)
	noticing.ruined = func(place: String) -> Variant:
		var spot := _area(place)
		return null if not buildings.works else not spot.is_empty() and buildings.ruined(spot[0], spot[1])
	people = people_script.new()
	people.setup(field)
	people.told = told.emit
	var map_data = data_script.new()
	map_data.setup(words_list)
	map_data.relief = load_part.call("format/relief.gd")
	map_data.fords = load_part.call("format/fords.gd")
	land = land_script.new()
	land.setup(field, map_data, houses_script.new(), props_script.new())
	reins = reins_script.new()
	reins.setup(field)
	shades = shades_script.new()
	shades.setup(field)
	types = types_script.new()
	types.setup(field)
	hand = hand_script.new()
	hand.setup(field, types, land.ground_at)
	maps = maps_script.new()
	maps.log_line.connect(log_line.emit)
	add_child(maps)
	return maps.setup(load_part, field, map_data)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## From the screens.
func hear(message: Dictionary) -> void:
	if is_ == Is.APART and message.get("m") != "put_back":
		return _hear_apart(message)
	match str(message.get("m", "")):
		"start":
			start(message)
		"continue":
			go_on(message)
		"save":
			save(str(message.get("slot", "")))
		"begin":
			if is_ == Is.READY:
				_begin()
		"pause":
			if is_ == Is.RUNNING:
				get_tree().paused = message.get("on", true) == true
		"again":
			if is_ in [Is.READY, Is.RUNNING, Is.OVER]:
				if message.has("level"):
					_start["chosen"] = _picked().merged({"difficulty": message.level}, true)
					_take_level()
				_again(message.get("fresh", false) == true)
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
		"music_ran":
			for t: float in _music_since:
				if absf(t - float(message.get("t", -1.0))) < 0.001:
					_music_since[t] -= int(float(message.get("seconds", 0.0)) * 1000.0)
		"seat":
			# Somebody may come or go while the battle is still made ready. The engine hears it once it is there.
			if _engine != null and is_ in [Is.READY, Is.RUNNING]:
				_engine.hear(message)
			elif is_ == Is.LOADING:
				_seats.append(message)
		"pace":
			_start["pace"] = message.times
			if _engine != null:
				_engine.hear(message)
		"answer", "skip", "call":
			if _engine != null and is_ == Is.RUNNING:
				_engine.hear(message)
				if get_tree().paused:
					_note_story()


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
	report = {}
	_seats = []
	told.emit({"m": "loading", "part": "checking", "share": 0.0, "why": _why_map()})
	if not _check() or not _take_notes(message):
		return
	if not await _war_is_saved(run):
		return
	if not war.remember(message.get("same_war") == true):
		return _problem("Your saved war couldn't be copied first, so nothing was started.")
	told.emit({"m": "loading", "part": "map", "share": 0.1, "why": _why_map()})
	var words: String = _reader.words(_s.get("title", "")).left(80)
	var away := [false]
	var elsewhere := Callable()
	if _may_be_apart():
		var way = joining.call() if joining.is_valid() else null
		var hand := {"start": _plain_start(), "seal": way.window.seal() if way != null else ""}         # by this it knows our window, see docs/way.md
		var others = _start.get("others")
		var there = match_begins.call() if others is Array else null
		if there != null:
			_match = there
			hand["people"] = there.list.call()
			hand["me"] = there.me
		elsewhere = func(c, picture) -> bool:
			if not second.waits():
				told.emit({"m": "loading", "part": "second", "share": 0.1})
			if there == null:                # `await` has to stand right before each of them, or the engine doesn't wait
				away[0] = await second.begin(c, picture, hand)
			else:
				away[0] = await second.begin_match(c, picture, hand, others.size() + 1)
			if not away[0]:
				log_line.emit("This battle runs in the window. " + second.why_not)
			return away[0]
	var why: String = await maps.load_map(_s, words, _faction(0), _faction(1), _reader.words, range(2, _teams.size()).map(_faction), elsewhere)
	if why != "":
		if run == _run:
			await _give_up(why)
		return
	if away[0]:
		if run == _run:
			_go_apart()
		return
	# Those who join build the same map and compare it with ours. So nothing is put on it before they are in.
	if _start.get("others") is Array:
		if run == _run and field.is_open() and not field.only_we_place():
			log_line.emit("This version of the game is different where units are placed, so the story couldn't keep that to itself.")
		told.emit({"m": "loading", "part": "players", "share": 0.5})
		while run == _run and field.is_open() and not others_in.call():
			var lost: String = others_lost.call() if others_lost.is_valid() else ""
			if lost != "":
				await _give_up(lost)
				return
			await get_tree().process_frame
		if run == _run and not field.is_open():
			return _gone()
	if run == _run:
		await _set_up(run)


# Whether this battle can run in a program of its own. If not, it comes in the window like any other, and nobody has to ask why.
func _may_be_apart() -> bool:
	if not wants_second.is_valid() or not wants_second.call() or _start.get("test") == true:
		return false
	if _start.get("others") is Array and not (match_begins.is_valid() and second.missing_match().is_empty()):
		return false
	var who: String = companions.who_needs_one_program(_s)
	if who != "":
		log_line.emit("The mod \"%s\" keeps this battle in one program." % who.left(40))
		return false
	# Only alone. In a match the mods talk with the others from the host's window, and nobody has moved that yet.
	return (_s.get("with_mods", {}).is_empty() or not _start.get("others") is Array) and second.missing().is_empty()


# What the second program needs to know. It reads the pack anew.
func _plain_start() -> Dictionary:
	var out := _start.duplicate(true)
	out.erase("reader")
	return out


# The battle runs in the second program now. This window is its guest and hands on what is said.
func _go_apart() -> void:
	if _far == null:
		_far = load_part.call("online/second_window.gd").new()
		if not _far.setup(load_part, self, joining.call() if joining.is_valid() else null):
			_far = null
			await _give_up("A part of The Scenario Box is missing or broken. Install it again.")
			return
		_far.told.connect(_far_told)
		_far.ticked.connect(ticked.emit)
		_far.left.connect(_far_left)
		_far.log_line = log_line.emit
		add_child(_far)
	is_ = Is.APART
	_then = ""
	_more_to_play = {}
	_paused = get_tree().paused
	_far.begin(_s, second, _match if _start.get("others") is Array else null)
	field.is_guest()
	for message in _seats:               # somebody came or went meanwhile
		_far.hear(message)
	_seats = []
	var lost: String = others_lost.call() if _start.get("others") is Array and others_lost.is_valid() else ""
	if lost != "":                       # the player has stopped waiting, or the lobby is gone
		_more_to_play = {"m": "problem", "text": lost}
		_leave_apart("page")


# What the player presses, while the battle is over there.
func _hear_apart(message: Dictionary) -> void:
	match message.m:
		"pause":
			get_tree().paused = message.get("on", true) == true       # the game lets the battle stand still, too
		"leave":
			_leave_apart(str(message.get("then", "page")))
		"again":
			if message.has("level"):
				_start["chosen"] = _picked().merged({"difficulty": message.level}, true)
			# Out of a save it's always from the map on, see `_again`.
			if not _start.get("others") is Array and message.get("fresh", false) != true and _far.needs_map == "" and (not _start.has("slot") or _start.get("notes") == true):
				companions.left()        # their parts over there hear it, too, and `ready` brings both back
				field.close_pause_menu()
				get_tree().paused = false
				_keys.end()
				return _far.again(message, _again_far.bind("down"))
			_again_far(_far.needs_map if _far.needs_map != "" else "wish" if message.get("fresh", false) == true else "loaded")
		"begin":
			_keys.end()
			_far.hear(message)
		"save":
			_far.hear(message, {"said": said_so_far.call() if said_so_far.is_valid() else []})
		"answer", "skip", "call", "pace", "seat":
			_far.hear(message)


# The slow way to begin anew, from the map on and in a new program: after a save, and if it can't be done over there.
func _again_far(why: String) -> void:
	if is_ != Is.APART:
		return
	_more_to_play = _start.merged({"m": "start", "same_war": true, "why_map": why}, true)
	_more_to_play.erase("slot")
	_more_to_play.erase("notes")
	_leave_apart("again")


## In the second program: whether "again" can be done here, on the same ground and with the window staying in.
func can_again() -> bool:
	return is_ in [Is.READY, Is.RUNNING, Is.OVER] and again_needs_map() == "" and field.is_open() and field.can_clear_quietly()


func _leave_apart(then: String) -> void:
	_then = then
	companions.left()                # while their parts over there can still hear it
	field.close_pause_menu()
	get_tree().paused = false
	_far.leave()


func _far_told(message: Dictionary) -> void:
	if is_ != Is.APART:
		return
	match message.m:
		"view":
			return field.look_at(Vector3(message.spot[0], message.spot[1], message.spot[2]))
		"ready":
			_keys.begin_hands(field)
			_mods_beside()
		"continued":               # out of a save: the player looks around first
			get_tree().paused = true
			if not field.open_pause_menu():
				get_tree().paused = false
			_mods_beside()
		"mod_saves":               # a mod over there reached a point at which it wants that
			companions.wants_save.emit()
			return
		"mod_goes":
			companions.wants_to_go.emit(message.to)
			return
		"problem":
			# It couldn't be set up over there. The window goes back to the menu first, as in `_give_up`.
			_more_to_play = {"m": "problem", "text": message.get("text", ""), "found": message.get("found", [])}
			return _leave_apart("page")
	told.emit(message)
	# A piece may go on from the briefing. Only the window knows since when, and a save over there needs it.
	if message.m == "music" and message.get("t") is float and message.t < 1.0 and music_began.is_valid():
		var ran: float = music_began.call(str(message.get("music", "")))
		if ran > 0.0:
			_far.hear({"m": "music_ran", "t": message.t, "seconds": ran})


# Other mods have their part in the battle over there, and theirs in the window here, as in the window of somebody who joined a friend.
# They hear of it once their part over there has said yes, so whatever they ask finds somebody.
func _mods_beside() -> void:
	var ids: Array = companions.wanted(_s).keys()
	if ids.is_empty():
		return
	if companions.carrier != null:
		companions.carrier.begin(ids, true, true)
	var about := _about()
	for other in ["carried", "clock"]:       # those are for the battle over there
		about.erase(other)
	for text in await companions.guest_ready(_s, about):
		log_line.emit(text)


# `why`: in the game's words, "" if the player left by a button of ours.
func _far_left(why: String) -> void:
	is_ = Is.LEAVING
	_run += 1
	companions.left()
	_keys.end()
	get_tree().paused = false
	await _wait_for_menu()
	var next := _more_to_play
	_more_to_play = {}
	if next.get("m") == "problem":
		return _problem(next.text, next.found)
	if _then == "" and second.has_died(why):
		return _problem("The battle ran in a program of its own, and that one stopped. Nothing of yours is lost but this battle. You can play it again.")
	_all_left(_then if _then != "" else "menu")
	if next.get("m") == "start":
		start(next)


## The same in the second program, before the game loads the map there. False if it can't be: then it stays an empty battle, and
## the window hears `problem`. `begin_second` goes on once the map stands.
func prepare_second(start_: Dictionary) -> bool:
	_is_second = true
	is_ = Is.LOADING
	_run += 1
	_start = start_.duplicate(true)
	report = {}
	_seats = []
	if not _read():
		return false
	var why: String = maps.begin(_s, _reader.words)
	if why != "":
		_problem(why)
	return why == ""


## The map stands and the window is in.
func begin_second() -> void:
	var run := _run
	var built: bool = maps.end()
	if not _check(false) or not _take_notes(_start):
		return
	if not built or not field.take_ground(_faction(0), _faction(1), range(2, _teams.size()).map(_faction)):
		return _problem("The land of this map couldn't be built.")
	if _start.get("others") is Array and not field.only_we_place():
		log_line.emit("This version of the game is different where units are placed, so the story couldn't keep that to itself.")
	await _set_up(run)


# For a start that goes on from a save in notes: reads it, and says if it doesn't fit. Any other start has none.
func _take_notes(message: Dictionary) -> bool:
	_noted = {}
	if message.get("notes") != true:
		return true
	var story: Dictionary = saves.read_notes(str(message.get("slot", "")))
	var why: String = saves.why_not(story, _s)
	if why == "" and story.start.get("scenario") != _start.scenario:
		why = "The story in this save is damaged."
	if why == "":
		why = _with_live(story.from.engine)
	if why == "":
		# Who isn't in the scenario can't be placed, and nobody has more men than it gives them.
		for n in story.from.groups:
			var on: String = story.from.groups[n]["in"]
			if not _s.get("groups", {}).has(n) or on != "" and (not story.from.groups.has(on) or on == n or story.from.groups[on]["in"] != ""):
				why = "The story in this save is damaged."
		if not story.from.protected.keys().all(func(p): return _s.get("people", {}).has(p)):
			why = "The story in this save is damaged."
	if why != "":
		_problem(why)
		return false
	_noted = story
	if story.start.has("carry"):     # the note on the page doesn't have it
		_start["carry"] = story.start.carry
	return true


# Waits while the game still writes down a war that the player just left. False if this start isn't wanted any more after that:
# meanwhile the player may have gone into a lobby, for example.
func _war_is_saved(run: int) -> bool:
	if not field.saves_a_war():
		return true
	await field.war_saved()
	if run != _run:
		return false
	var why: String = busy.call() if busy.is_valid() else ""
	if why == "" and not field.menu_is_up():
		why = "A scenario can only be started from the main menu."
	if why != "":
		_problem(why)
	return why == ""


# Everything that can be wrong before the map is loaded. Without `from_menu` the game is loading a battle already.
func _check(from_menu := true) -> bool:
	var lost: Array = field.missing()
	if not lost.is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
		_problem("This version of Defilade has changed, and The Scenario Box can't start battles in it yet. An update of the mod is needed.")
		return false
	if from_menu and not field.menu_is_up():
		_problem("A scenario can only be started from the main menu.")
		return false
	if not _read():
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
	for part in [[noticing, WATCH_WORDS, "notices what soldiers see"], [people, PEOPLE_WORDS, "has people with a name and a skill of their own"],
			[supplies, SUPPLY_WORDS, "asks about ammunition or helps up the wounded"], [buildings, BUILDING_WORDS, "brings buildings down or asks about them"],
			[hand, PUT_WORDS, "sets groups down somewhere else"]]:
		lost = part[0].missing()
		part[0].works = lost.is_empty()
		if not lost.is_empty():
			log_line.emit("Missing in this version of the game: " + ", ".join(lost))
			# Unit types have a skill, too, and look after themselves.
			if ["people", "places", "groups", "events", "own_steps"].any(func(x): return _has_word(_s.get(x, {}), part[1])):
				_problem("This scenario %s, and this version of Defilade has changed, so The Scenario Box can't do that. An update of the mod is needed." % part[2])
				return false
	lost = mines.missing()
	mines.works = lost.is_empty()
	_mines_lost = not mines.works and _has_word([_s.get("events", {}), _s.get("own_steps", {})], MINE_WORDS)
	if not mines.works:
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
	lost = reins.missing()
	reins.works = lost.is_empty()
	if not lost.is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
		if _s.get("groups", {}).values().any(func(g): return g.has("players")) or _has_word([_s.get("events", {}), _s.get("own_steps", {})], ["may_lead"]):
			_problem("This scenario says which groups players can lead, and this version of Defilade has changed, so The Scenario Box can't do that. An update of the mod is needed.")
			return false
	if types.used(_s):
		lost = types.missing()
		if not lost.is_empty():
			log_line.emit("Missing in this version of the game: " + ", ".join(lost))
			_problem("This scenario has unit types of its own, and this version of Defilade has changed, so The Scenario Box can't make them. An update of the mod is needed.")
			return false
	_take_level()
	if "bases" in _s.get("needs", []):
		_problem("This scenario needs bases and buying, and The Scenario Box can't do that yet.")
		return false
	var gone: String = companions.why_missing(_s)
	if gone != "":
		_problem(gone)
		return false
	_teams = teams_of(_s.sides)
	if _s.sides.size() > 2 and not field.missing_more_sides().is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(field.missing_more_sides()))
		_problem("This version of Defilade has changed, and The Scenario Box can't have more than two sides in it yet. An update of the mod is needed.")
		return false
	return true


# The scenario itself, checked for mistakes.
func _read() -> bool:
	# The editor hands over what it has open, already checked, because it may not be in a file yet.
	_reader = _start.get("reader")
	if _reader == null:
		_reader = load_part.call("format/reader.gd").new()
		_reader.words_list = words_list
		_reader.absent = _start.get("absent", [])
		var checker = load_part.call("format/checker.gd").new()
		var good: bool = _reader.open(str(_start.get("pack", "")))
		if good and speak.is_valid():
			speak.call(_reader)
		if good:
			checker.setup(_reader, load_part)
			checker.check()
		else:
			checker.r = _reader
		# A mistake in another scenario of the pack doesn't matter here. The page sees it the same way.
		var wrong: Array = checker.stops(str(_start.get("scenario", ""))) if good else _reader.found
		if not good or not wrong.is_empty():
			_problem("This scenario has mistakes, so it can't be played.", wrong)
			return false
	_s = _reader.for_play(str(_start.get("scenario", "")), str(_start.get("campaign", "")), _start)
	_written = _s
	if _s.is_empty():
		_problem("There is no scenario called \"%s\" in this pack." % str(_start.get("scenario", "")))
		return false
	if _is_second:
		_start["reader"] = _reader       # it is read before the map, and checked for this version of the game after it
	return true


# Whether one of these words is anywhere in the scenario. Orders name theirs as `"do": "search"`.
static func _has_word(data, list: Array) -> bool:
	if data is Dictionary:
		return data.get("do") is String and data["do"] == "search" and "notices" in list or data.keys().any(func(k): return k in list or _has_word(data[k], list))
	return data is Array and data.any(_has_word.bind(list))


## Which of the game's sides, from 0 on, each side of a scenario is. The first that players lead is the first.
static func teams_of(sides: Dictionary) -> Dictionary:
	var teams := {}
	for side in sides:
		if sides[side].get("led_by") == "players" and not 0 in teams.values():
			teams[side] = 0
	for side in sides:
		if not teams.has(side):
			teams[side] = teams.size()
	return teams


# "west" and "east" look like it. Other names get what is left, and from the third side on they take turns.
func _faction(team: int) -> int:
	if team > 1 and not _teams.find_key(team) in ["west", "east"]:
		return team % 2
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


# What the picked difficulty changes. Asked anew when the player tries it again on an easier one.
func _take_level() -> void:
	_level = _s.levels.get(load_part.call("story/engine.gd").chosen_in(_s, _picked()).get("difficulty"), {})
	_level_lost = false
	if not _level.is_empty() and not types.missing().is_empty():
		# The battle can still be played, only as easy or hard as usual.
		log_line.emit("Missing in this version of the game, so the difficulty doesn't change anybody: " + ", ".join(types.missing()))
		_level = {}
		_level_lost = true


# From empty ground to "ready".
func _set_up(run: int) -> void:
	_bring_in(_noted.from.engine.get("live", {}) if not _noted.is_empty() else {})
	told.emit({"m": "loading", "part": "works", "share": 0.6, "why": _why_map()})
	var changed: Array = await land.lay(_s.map, _teams, func(share): told.emit({"m": "loading", "part": "works", "share": 0.6 + 0.2 * share, "why": _why_map()}))
	if run != _run:
		return
	if not field.is_open():
		_gone()
		return
	# The mission goes on without what couldn't be built. The maker reads here what is missing.
	for x in changed:
		if x.why != "":
			log_line.emit("map.%s: %s" % [x.id, x.why])
	buildings.look_at_new_map()
	_to_fall = _named_to_fall(_written, {}).keys()
	told.emit({"m": "loading", "part": "placing", "share": 0.8, "why": _why_map()})
	_empty_field()
	var short := []
	var engine_script = load_part.call("story/engine.gd")
	var chosen: Dictionary = engine_script.chosen_in(_s, _picked())
	var from := _from()
	for n in _in_order() if from.is_empty() else _in_order_then(from):
		if from.groups.has(n) if not from.is_empty() else (_s.groups[n].get("waits", false) != true and not engine_script.is_left_out(_s.groups[n], chosen)):
			if not (_place(n) if from.is_empty() else _place_as_then(n, from)):
				short.append(n)
			await get_tree().process_frame
			if run != _run:
				return
			if not field.is_open():
				_gone()
				return
	if "fog" in _s.get("needs", []):
		field.fog_on()
	_engine = engine_script.new()
	_engine.setup(_s if _noted.is_empty() else _written, self, _engine_start())
	if not _noted.is_empty():
		_engine.live_from_save(from.engine.get("live", {}))
	_engine.hear({"m": "placed", "missing": short})
	for message in _seats:
		_engine.hear(message)
	_seats = []
	if not short.is_empty():
		log_line.emit("Not everyone found room: " + ", ".join(short))
	if not _noted.is_empty() and not _engine.is_whole(from.engine):
		await _give_up("The story in this save is damaged.")
		return
	_windows = saves.windows_of(_start if _noted.is_empty() else _noted, _s.get("seats", {}))
	_way_alone()
	var why: String = await companions.ready(_s, _about(), _noted.get("states", {}), _windows)
	if run != _run:
		return
	if why != "":
		await _give_up(why)
		return
	if not from.is_empty():
		await _begin_in_the_middle(from)
		return
	# The game hears a key before our screens do, and asks for some in every frame. Its camera would move behind the briefing.
	if not _start.has("others") and not _is_second:
		_keys.begin_hands(field)
	is_ = Is.READY
	told.emit({"m": "ready"})


# What a companion hears about the battle, besides its own data and state.
# In a match online.gd does it, because it knows when the others are in.
func _way_alone() -> void:
	if alone_begins.is_valid() and not _start.has("others"):
		alone_begins.call(_s)


func _about() -> Dictionary:
	return {"scenario": str(_start.get("scenario", "")), "seat": own_seat(), "seats": [own_seat()] + others_there(), "difficulty": str(_picked().get("difficulty", "normal")), "clock": _clock,
		"players": 1 + (_start.others.size() if _start.get("others") is Array else 0), "test": _start.get("test") == true, "window": not _is_second, "leader": true, "carried": _start.get("carry", {})}


## Why the battle can't go over to this scenario of the same pack, or "".
func why_not_to(scenario_: String, carry := {}) -> String:
	if is_ != Is.RUNNING or _adopted:
		return "No battle of a scenario is running."
	if _start.get("test") == true:
		return "A try from the editor stays in its own scenario."
	if _is_second and JSON.stringify(carry).length() > MOST_FAR:
		return "It is too much to take along: at most %d letters from a battle in a program of its own." % MOST_FAR
	return "" if _reader.scenarios.has(scenario_) else "This pack has no scenario \"%s\"." % scenario_.left(60)


# --- From a later moment -----------------------------------------------------------------------

# The moment at which the battle begins, or {}: out of a dry run, for a try from the editor, or out of a save in notes.
func _from() -> Dictionary:
	if not _noted.is_empty():
		return _noted.from
	return _start.from if _start.get("test") == true and _start.get("from") is Dictionary else {}


# Vehicles first, then whoever sat in them.
func _in_order_then(from: Dictionary) -> Array:
	var all: Array = from.groups.keys()
	return all.filter(func(n): return from.groups[n]["in"] == "") + all.filter(func(n): return from.groups[n]["in"] != "")


# Where the dry run had them, with as many as it had left. Who fell there isn't among them.
func _place_as_then(n: String, from: Dictionary) -> bool:
	var then: Dictionary = from.groups[n]
	var all: bool = _place(n, Vector3(then.at[0], 0.0, then.at[1]), then["in"])
	var g: Dictionary = _groups[n]
	var gone: Array = g.vehicles.slice(0, maxi(0, int(then.vehicles_at_start) - int(then.vehicles)))
	var dead: Array = _s.groups[n].get("people", []).filter(func(p): return p in from.dead and is_instance_valid(_people.get(p)))
	for p in dead:
		gone.append(_people[p])
		_people[p] = null
	# The dry run counts two men with each vehicle.
	var fell: int = int(then.men_at_start) - int(then.men) - 2 * (int(then.vehicles_at_start) - int(then.vehicles)) - dead.size()
	for i in range(g.men.size() - 1, -1, -1):
		if fell > 0 and not g.men[i] in gone and not g.men[i] in _people.values():
			gone.append(g.men[i])
			fell -= 1
	if not gone.is_empty():
		field.remove(gone)
		g.men = g.men.filter(func(u): return not u in gone)
		g.vehicles = g.vehicles.filter(func(u): return not u in gone)
	return all


# No briefing: the story goes on where the dry run was, and orders under way are given once more.
func _begin_in_the_middle(from: Dictionary) -> void:
	if not field.begin():
		await _give_up("The battle couldn't be started.")
		return
	_begun = true
	var alone := not _start.has("others") and not _is_second
	if not _noted.is_empty() and alone:        # as after loading: the player looks around first. With others a battle can't stand still
		get_tree().paused = true
		_paused = true
	_clock = from.clock
	field.set_clock(_clock)
	_engine.load_state(from.engine, not _noted.is_empty())
	for n in from.groups:
		var was: Dictionary = from.engine.groups[n]
		if was.has("players"):           # a step said it. The engine has it already, and `owner` below asks for it
			_groups[n].players = was.players
		if was.owner != "" and not _units(n).is_empty():
			var message := {"m": "owner", "group": n, "who": was.owner, "seat": was.get("seat", _groups[n].seat), "lent": was.get("lent", false)}
			if was.get("aim", "") is Array or was.get("aim", "") != "":
				message["at" if was.aim is Array else "place"] = was.aim
			_carry_out(message)
	for p in from.dead:
		_people[p] = null            # also of a group that is gone as a whole
	for n in from.get("began", {}):  # what counts for "half of them" and "gone", also for whoever has nobody left
		if _groups.has(n):
			_groups[n].men_at_start = int(from.began[n][0])
			_groups[n].vehicles_at_start = int(from.began[n][1])
			_groups[n].sent = true
	for p in from.protected:
		people.protect(p, from.protected[p])
	is_ = Is.RUNNING
	_look_at_own()
	told.emit({"m": "continued", "clock": _clock, "said": from.get("said", []), "above": _noted.get("above", {})})
	for message in _engine.picture():
		_pass_on(message)
	ticked.emit(_clock)
	if not _noted.is_empty() and alone and not field.open_pause_menu():
		get_tree().paused = false


func _forget_all() -> void:
	types.forget()
	buildings.come_down([])
	mines.forget()
	_groups = {}
	_orders = {}
	_last_steps = {}
	_gunners = {}
	_shells = []
	_booms = [0.0, 0]
	_people = {}
	_were = {}
	_around = []
	_music_since = {}
	_loaded = false
	_given = {}
	brought = {}
	_told = {}
	_heard_last = -1
	_begun = false
	_paused = false
	_next_slip = 0.0
	_look = 0.0


# Everything we know about a battle, before anybody is on the field.
func _empty_field() -> void:
	_forget_all()
	for n in _s.get("groups", {}):
		_groups[n] = _new_group(n)
	noticing.begin(_groups, _people)
	people.begin(_s.get("people", {}), _people, _s.sides.keys(), _reader.words)
	for p in _s.get("places", {}).values():
		if p.has("seen_by"):
			noticing.look_for(p.seen_by)
		if p.has("around") and not p.around in _around:
			_around.append(p.around)


# What was picked inside of the roles. The engine looks whether the scenario offers it.
func _picked() -> Dictionary:
	return _start.chosen if _start.get("chosen") is Dictionary else {}


func _engine_start() -> Dictionary:
	var out := {"seed": int(_start.get("seed", randi() % 1000000)), "stage": str(_start.get("stage", "")),
		"remember": _start.get("remember", {}), "test": _start.get("test", false) == true, "seats": {}, "chosen": _picked(), "pace": _start.get("pace", 1.0)}
	var seat := str(_start.get("seat", ""))
	if _s.get("seats", {}).has(seat):
		out.seats[seat] = "player"
	if _start.has("others"):
		out["host"] = seat                # with others, a tied vote goes by the host
	for other in _start.get("others", []):
		out.seats[other] = "player"
	return out


## Battle time, and what an empty screen has to show now, for somebody who joins.
func time() -> float:
	if is_ == Is.APART:
		return _far.time
	return _clock if is_ == Is.RUNNING else 0.0


func picture() -> Array:
	if is_ == Is.APART:
		return _match.picture() if _match != null else []
	if _engine == null:
		return []
	var all: Array = _engine.picture().map(_with_spot).map(_by_the_clock)
	var fell: Dictionary = land.fallen()
	if not fell.is_empty():
		all.append({"m": "ruins", "fell": JSON.stringify(fell)})     # for land.gd on the other computers, not for a screen
	return all


func _begin() -> void:
	_keys.end()
	if not field.begin():
		await _give_up("The battle couldn't be started.")
		return
	_begun = true
	_clock = 0.0
	field.set_clock(_clock)
	is_ = Is.RUNNING
	_look_at_own()
	if _level_lost:
		told.emit({"m": "card", "text": "This battle is as on Normal", "sub": "Defilade has changed, and the Box can't make men stronger or weaker in it yet.", "seconds": 8.0})
	if _mines_lost:
		told.emit({"m": "card", "text": "No mines in this battle", "sub": "Defilade has changed, and the Box can't lay mines in it yet. Everything else goes on.", "seconds": 8.0})


# A battle begins with the view on the player's own men. The game's own view was on the middle of the map, so whoever began The
# Quiet Road looked at an empty village and never saw the trucks (the user, December 2026).
func _look_at_own() -> void:
	var seat := own_seat()
	var side: String = _s.get("seats", {}).get(seat, {}).get("side", "")
	var all := _groups.keys().filter(func(n: String) -> bool: return _groups[n].side == side or side == "" and (is_above(seat) or may_lead(n, seat)))
	# Those of others, or that the player only finds later, count only if there is nobody else.
	var own := all.filter(func(n: String) -> bool: return may_lead(n, seat) or seat != "" and _groups[n].seat == seat)
	for some in [own, all]:
		var units := []
		for n in some:
			units.append_array(field.able(_units(n)))
		if not units.is_empty():
			var at := middle_to_see(units.map(func(u) -> Vector3: return u.global_position))
			if _is_second:
				told.emit({"m": "view", "spot": [at.x, at.y, at.z]})
			else:
				field.look_at(at)
			return


## The middle of them all, or the one nearest to it if nobody would be in sight there.
static func middle_to_see(at: Array) -> Vector3:
	var middle := Vector3.ZERO
	for p in at:
		middle += p / at.size()
	var nearest: Vector3 = at[0]
	for p in at:
		if p.distance_squared_to(middle) < nearest.distance_squared_to(middle):
			nearest = p
	return middle if nearest.distance_to(middle) <= IN_SIGHT else nearest


# --- Groups ------------------------------------------------------------------------------------

# Whose it was stays known, for a group that comes once more, and so does what a step said about players. The engine keeps both, too.
func _new_group(n: String) -> Dictionary:
	return {"side": _s.groups[n].side, "team": _teams[_s.groups[n].side], "men": [], "vehicles": [], "men_at_start": 0, "vehicles_at_start": 0,
		"owner": "", "seat": seat_of(n), "players": _groups[n].players if _groups.has(n) else _s.groups[n].get("players"), "lent": false, "general": null, "aim": Vector3.INF, "seated": false, "sent": false, "quiet": false, "hiding": {}, "home": {}}


# Groups others ride in come first.
func _in_order() -> Array:
	var all: Array = _s.get("groups", {}).keys()
	return all.filter(func(n): return not _s.groups[n].has("rides")) + all.filter(func(n): return _s.groups[n].has("rides"))


func _units(n: String) -> Array:
	return _groups[n].men + _groups[n].vehicles if _groups.has(n) else []


# False if somebody found no room.
func _place(n: String, there := Vector3.INF, vehicle := "") -> bool:
	var g: Dictionary = _groups[n]
	if brought.has(n):
		var by_hand: Callable = brought[n]
		brought.erase(n)
		by_hand.call(g)
		for u in _units(n):
			u.set_meta(&"scenario_group", n)
		g.sent = true
		return not _units(n).is_empty()
	var start = _s.groups[n].get("at", _s.groups[n].get("rides", ""))
	var at := Vector3(start[0], 0.0, start[1]) if start is Array else _spot(start, true)
	if there == Vector3.INF:
		vehicle = _s.groups[n].get("rides", "")
	var rides := vehicle != ""
	if there != Vector3.INF:
		at = there
	elif rides and not _s.groups[n].has("at"):
		if field.able(_units(vehicle)).is_empty():
			return false            # nothing is there to sit in
		at = field.middle(_units(vehicle))
	var wanted := 0
	var i := 0
	var with_class: Array = _reader.own_men(_s.groups[n], _s.get("people", {}))
	var own: Array = with_class.map(func(p): return [p, _class_of(p)])
	for p in with_class:
		_people.erase(p)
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
				var room: int = maxi(0, field.SQUAD - kinds.size())
				_place_men(g, type, kinds, own.slice(0, room), at + _beside(i))
				own = own.slice(room)
				i += 1
	while not own.is_empty():            # nobody had room for them
		_place_men(g, {}, [], own.slice(0, field.SQUAD), at + _beside(i))
		own = own.slice(field.SQUAD)
		i += 1
	wanted += with_class.size()
	for u in _units(n):
		u.set_meta(&"scenario_group", n)
	if _s.groups[n].has("facing"):
		field.turn(_units(n), float(_s.groups[n].facing))
	if not rides:
		_hide_from_the_start(n, at)
	var free: Array = g.men.filter(func(m): return not with_class.any(func(p): return _people.get(p) == m))
	for person in _s.groups[n].get("people", []):
		if person in with_class:
			if _people.has(person):
				types.give_person(_people[person], _class_of(person), people.enter.bind(person))
		elif not free.is_empty():
			_people[person] = free.pop_front()
			people.enter(person)
	var changes: Dictionary = _level.get("ours" if g.team == 0 else "theirs", {})
	if not changes.is_empty():
		types.harder(_units(n), changes)
	field.note_health(_units(n))
	g.sent = true
	g.men_at_start = _men(n)
	g.vehicles_at_start = g.vehicles.size()
	if rides:
		field.board(g.men, _groups[vehicle].vehicles, true)
	return _units(n).size() >= wanted


# Whoever comes to lie in wait where they are placed is hidden at once.
func _hide_from_the_start(n: String, at: Vector3) -> void:
	var order = _s.groups[n].get("order")
	if not order is Dictionary or order.get("do") != "hold" or order.get("quiet") != true or not _groups[n].owner in ["", "story"]:
		return
	var aim := _aim(order)
	if not aim.is_empty() and field.flat(aim[0]).distance_to(field.flat(at)) <= aim[1]:
		field.put_in_hides(_units(n), aim[0], aim[1])


# One squad. `own` are people who are men of their own, as [name, type]. They come first, so that they are easy to tell.
func _place_men(g: Dictionary, type: Dictionary, kinds: Array, own: Array, at: Vector3) -> void:
	var first: Array = own.map(func(o): return field.squads_for(o[1].unit, 1, types.kinds(o[1]))[0][0])
	var made: Array = types.dressed(type, g.team, field.place_squad.bind(g.team, first + kinds, at), own.map(func(o): return o[1]))
	for i in mini(own.size(), made.size()):
		_people[own[i][0]] = made[i]
	if not type.is_empty():
		types.give(made.slice(own.size()), type)
	g.men.append_array(made)


# What a person with a "class" is made from: a unit type, or a unit of the Box as it is.
func _class_of(person: String) -> Dictionary:
	var word: String = _s.people[person]["class"]
	return _s.get("unit_types", {}).get(word, {"unit": word, "with": {}})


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


# [middle, radius] of a place, also of one that moves. Empty while it is nowhere.
func _spot_of(place: String) -> Array:
	var p: Dictionary = _s.get("places", {}).get(place, {})
	var at := Vector3.INF
	if p.has("around"):
		at = _middle_of(p.around)
	elif p.has("seen_by"):
		var seen: Array = noticing.last_seen(p.seen_by)
		at = Vector3(seen[0].x, 0.0, seen[0].z) if not seen.is_empty() else at
	elif not p.is_empty():
		at = _spot(place)
	return [at, _radius(place)] if at != Vector3.INF else []


# The same, for asking who is inside. Nobody is inside a path.
func _area(place: String) -> Array:
	return [] if _s.places.get(place, {}).has("path") else _spot_of(place)


## Whether a spot lies in a place of the mission.
func is_at(place: String, spot: Vector2) -> bool:
	var area := _area(place)
	return not area.is_empty() and spot.distance_to(Vector2(area[0].x, area[0].z)) <= area[1]


func _moves(place: String) -> bool:
	var p: Dictionary = _s.places.get(place, {})
	return p.has("around") or p.has("seen_by")


# Where a message wants something to happen: at a place, or at a point.
# For watch.gd: the sounds of the story that people can hear now, with where they are.
func _noises() -> Array:
	var out := []
	for one in _engine.noises() if _engine != null else []:
		var aim := _aim(one)
		if not aim.is_empty() and aim[0] != Vector3.INF:
			out.append({"sound": one.sound, "at": aim[0], "far": one.carries + (aim[1] if one.has("place") else 0.0)})
	return out


func _aim(message: Dictionary) -> Array:
	if message.get("at") is Array:
		return [Vector3(message.at[0], 0.0, message.at[1]), maxf(4.0, float(message.get("radius", NEAR)))]
	return _spot_of(str(message.get("place", "")))


# Where a group or a person is, or was when the last of them fell. INF if they were never there.
func _middle_of(n: String) -> Vector3:
	var were: Array = _were.get(n, [Vector3.INF, -INF, false])
	if _clock - were[1] < MOST_STEP and _clock >= were[1]:
		return were[0]
	var units := _units(n) if _groups.has(n) else [_people[n]] if _people.has(n) else []
	var on: Array = field.able(units)
	var able := not on.is_empty()
	if not able:
		on = field.there(units)
	were = [were[0] if on.is_empty() else field.average(on), _clock, able]
	_were[n] = were
	return were[0]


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


## `n` may be a person or a side, too.
func inside(n: String, place: String):
	return noticing.inside(n, place) if _groups.has(n) or _s.get("people", {}).has(n) or _s.sides.has(n) else null


func side_inside(side: String, place: String):
	return noticing.inside(side, place)


## Once, before the first tick: what the engine wants to be told about.
func watch(list: Array) -> void:
	noticing.ask(list)


## The answer to one of these questions, by its number.
func watched(i: int):
	return noticing.answer(i)


func person(n: String) -> String:
	if not _people.has(n):
		return "away"
	var man = _people[n]
	if not is_instance_valid(man) or man.dead:
		return "dead"
	return "wounded" if man.downed else "well"


## With one name, asked by the engine: `[x, z]` of a group, a person or a place.
## With two, asked by the screens: `[x, y, z]` of what to look at. Height is that of the unit, or 0.
func where(what: String, n := ""):
	if is_ == Is.APART:
		return _far.where(what, n)
	if n == "":
		var spot := [_middle_of(what)] if _groups.has(what) or _people.has(what) else _spot_of(what)
		return [spot[0].x, spot[0].z] if not spot.is_empty() and spot[0] != Vector3.INF else null
	var at = null
	match what:
		"place":
			var spot := _spot_of(n)
			if not spot.is_empty():
				at = spot[0]
		"group":
			if not field.able(_units(n)).is_empty():
				at = field.middle(_units(n))
		"person":
			if _people.has(n) and is_instance_valid(_people[n]):
				at = _people[n].global_position
	return [at.x, at.y, at.z] if at != null else null


# --- Gods Eye View -----------------------------------------------------------------------------

## The scenario of this battle, with what the host added. Whoever changes it goes through the engine.
func scenario() -> Dictionary:
	return _engine.scenario() if _engine != null else _s


## The story engine, or null while there is no battle.
func engine():
	return _engine


func words(text) -> String:
	return _reader.words(text)


func seat_is_taken(seat: String) -> bool:
	return _engine != null and _engine.seat_is_taken(seat)


## A skirmish that runs already becomes a battle we can change: a scenario with nothing in it but two sides and who is there.
## Its ending, its map and the saved war stay as they are. "" or why not.
func adopt() -> String:
	if is_ != Is.IDLE:
		return "Another battle is on its way."
	var lost: Array = field.missing() + field.missing(field.TAKEN_NEEDS, {}, field.TAKEN_GAME_NEEDS)
	if not lost.is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
		return "This version of Defilade has changed, and The Scenario Box can't change battles in it yet. An update of the mod is needed."
	if field.only_shown():
		return "This battle isn't run by this window, so it can't be changed from here."
	if not field.adopt():
		return "There is no battle here."
	_run += 1
	_start = {"scenario": "skirmish", "seat": "host"}
	_reader = load_part.call("format/reader.gd").new()
	_reader.words_list = words_list
	var own: String = "west" if field.own_team() == 0 else "east"
	_reader.pack = {"format": 1}
	_reader.scenarios = {"skirmish": {"format": 1, "title": "Skirmish", "map": {"code": ""}, "places": {}, "groups": {}, "events": {}, "ends_by": "events", "wiped_out": "goes_on",
		"sides": {"west": {"led_by": "players" if field.led_by_people(0) else "ai"}, "east": {"led_by": "players" if field.led_by_people(1) else "ai"}},
		"seats": {"host": {"side": own, "name": "You"}}}}
	_s = _reader.for_play("skirmish")
	_written = _s
	_teams = {"west": 0, "east": 1}
	_forget_all()
	for part in [noticing, people, reins]:
		part.works = part.missing().is_empty()
	noticing.begin(_groups, _people)
	people.begin({}, _people, _s.sides.keys(), _reader.words)
	_engine = load_part.call("story/engine.gd").new()
	_engine.setup(_s, self, {"seed": randi() % 1000000, "seats": {"host": "player"}, "host": "host"})
	_adopted = true
	field.wipe(&"scenario_group")          # of a scenario in which this battle was saved, if its story didn't come along
	_clock = 0.0
	field.set_clock(_clock)
	is_ = Is.RUNNING
	# It begins before anybody is in it, or everybody would get their leader anew and the game's own AI would lose its soldiers.
	_engine.tick(0.0)
	_take_in()
	told.emit({"m": "adopted"})
	return ""


## The engine asks before a side with nobody left has lost.
func may_yet_come(side: String) -> bool:
	return brings.is_valid() and brings.call(side)


func is_adopted() -> bool:
	return _adopted


## Lets go of a skirmish. It goes on without us.
func release() -> void:
	if not _adopted:
		return
	_adopted = false
	_run += 1
	for n in _groups:
		for u in field.there(_units(n)):
			u.remove_meta(&"scenario_group")
	_let_go_of_engine()
	field.release()
	types.forget()
	_groups = {}
	_orders = {}
	_last_steps = {}
	_gunners = {}
	_people = {}
	_shells = []
	is_ = Is.IDLE
	told.emit({"m": "released"})


# Whoever is on the field without a group gets one: a squad or a vehicle each. Its commander goes on leading it: the player, or
# the game's own AI, which doesn't hear of us before the host gives the group an order.
func _take_in() -> void:
	var owners := {}
	_own_copy()
	for x in field.squads_and_vehicles(func(u): return u.has_meta(&"scenario_group")):
		if not int(x[0]) in _teams.values():
			continue                     # a third side, which a scenario doesn't know
		var side: String = _teams.find_key(int(x[0]))
		var n := "was_%d" % (_groups.size() + 1)
		var at: Vector3 = field.middle(x[1])
		var is_vehicle: bool = not field.is_man(x[1][0])
		_s.groups[n] = {"side": side, "units": [], "at": [snappedf(at.x, 0.1), snappedf(at.z, 0.1)], "counted_in": "vehicles" if is_vehicle else "men"}
		if _s.sides[side].led_by == "players":
			_s.groups[n]["players"] = true         # so that it can go back to them
		var g := _new_group(n)
		g.owner = "player" if _s.sides[side].led_by == "players" else "ai"
		g["vehicles" if is_vehicle else "men"] = x[1]
		if not is_vehicle:
			g["kinds"] = x[1].map(func(m): return int(m.cls.kind))       # whom Gods Eye View brings back for the fallen
		g.sent = true
		_groups[n] = g
		g.men_at_start = _men(n)
		g.vehicles_at_start = g.vehicles.size()
		for u in x[1]:
			u.set_meta(&"scenario_group", n)
		owners[n] = g.owner
	var groups := {}
	for n in owners:
		groups[n] = _s.groups[n]
	_engine.live_here(groups, owners)


## Carries out what the engine has to say, without letting time pass. So a change is there at once, also in a pause.
## Twice, because it goes on after the answers: units that have come get their owner and their first order.
func nudge() -> void:
	for i in 2:
		if is_ != Is.RUNNING or not field.is_open():
			return
		_engine.tick(0.0)
		_hand_on()
	if get_tree().paused:
		_note_in = NOTE_AFTER


## The units of a group, for the parts of Gods Eye View: {"men", "vehicles", "team", "side", "owner", ...}. {} for none.
func group_of(n: String) -> Dictionary:
	return _groups.get(n, {})


## The man who is this person, or null.
func man_of(who: String):
	return _people.get(who)


## A group as the screen shows it. {} for one that isn't on the field.
func about(n: String) -> Dictionary:
	var g: Dictionary = _groups.get(n, {})
	if g.is_empty() or not g.sent:
		return {}
	var at := _middle_of(n)
	var e: Dictionary = _s.groups[n]
	return {"side": g.side, "title": words(e.get("name", "")), "units": e.get("units", []), "men": _men(n), "men_at_start": g.men_at_start,
		"vehicles": field.able(g.vehicles).size(), "vehicles_at_start": g.vehicles_at_start, "at": [at.x, at.z] if at != Vector3.INF else null,
		"owner": g.owner, "order": {"do": _orders[n]["do"], "place": _orders[n].place} if _orders.has(n) else {},
		"seat": e.get("seat", ""), "people": e.get("people", []).filter(func(p): return _people.has(p))}


## Where men find cover around a point (`cover_near` in field.gd).
func cover_near(at: Vector3, radius: float, foe := Vector3.INF) -> Array:
	return field.cover_near(at, radius, foe)


func knows_cover() -> bool:
	return field.knows_cover()


## What runs, as a file: [reader, name of the scenario].
func live_source() -> Array:
	return [_reader, str(_start.get("scenario", ""))]


## Why this version of the game can't do what stands in these entries or steps, in words for the player, or "".
func live_lacks(data) -> String:
	for part in [[noticing, WATCH_WORDS, "what units notice"], [people, PEOPLE_WORDS, "anything about people with a name"], [supplies, SUPPLY_WORDS, "anything about ammunition or help up the wounded"], [buildings, BUILDING_WORDS, "buildings that come down"],
			[mines, MINE_WORDS, "mines that are laid during a battle"], [hand, PUT_WORDS, "groups that are set down somewhere else"]]:
		if not part[0].works and _has_word(data, part[1]):
			return "This version of Defilade has changed, and The Scenario Box can't handle %s in it yet." % part[2]
	return ""


# The engine takes changes in by itself, and has to see what is new. So each has a scenario of its own from the first one on.
func _own_copy() -> void:
	if is_same(_s, _engine.s):
		_s = _s.duplicate()
		_s.groups = _s.groups.duplicate()


## Entries as in a scenario, or null for one that is taken out. Has to come before the engine hears of them, because
## the engine then asks about them. It has checked nothing.
func live_parts(parts: Dictionary) -> void:
	_own_copy()
	for part in parts:
		_s[part] = _s.get(part, {}).duplicate()
		for n in parts[part]:
			if parts[part][n] != null:           # what is taken out stays known, because orders under way may name it
				_s[part][n] = parts[part][n]
	if parts.has("people"):
		people.know(_s.people)
	for n in parts.get("groups", {}):
		if not _groups.has(n):
			_groups[n] = _new_group(n)
	for p in parts.get("places", {}).values():
		if p != null and p.has("seen_by"):
			noticing.look_for(p.seen_by)
		if p != null and p.has("around") and not p.around in _around:
			_around.append(p.around)


# --- Saving in the middle, and going on from there ---------------------------------------------

## Whether the player may save here: in a battle that runs, and not in a try from the editor. With others only the host, and only in
## notes, because the game saves no match.
func may_save() -> bool:
	if is_ == Is.APART:
		return _far.may_save
	return is_ == Is.RUNNING and not _adopted and not _saving and _start.get("test") != true and (_in_notes() or not _start.has("others") and field.can_save())


# Whether this scenario is saved without the game's own saves.
func _in_notes() -> bool:
	return _written.get("saved_as", "battle") == "notes" or _is_second and not _start.has("others")        # the game saves no battle of a second program for us


## Saves the battle and its story in one of the places this scenario has (`slot` in saves.gd). A save that is there already stays until
## the new one is safe.
func save(place: String) -> void:
	if not may_save() or not saves.is_slot(place):
		return told.emit({"m": "saved", "good": false, "text": "This battle can't be saved right now."})
	_saving = true
	var run := _run
	var stood := get_tree().paused
	if not _start.has("others"):     # a match goes on, and notes are written within one frame
		get_tree().paused = true
		for i in 2:                  # so that everybody hears that the battle stands still
			await get_tree().process_frame
	var why := "The battle is over."
	var windows: Dictionary = await companions.window_parts() if run == _run else {}
	if run == _run and is_ == Is.RUNNING:
		if companions.has_way():
			_windows = saves.windows_of({"windows": windows}, _s.get("seats", {}))
			if _windows.size() < windows.size():
				log_line.emit("What some windows wanted to keep was too much for the save.")
		var handed: Dictionary = companions.states(_s)
		if handed.why != "":
			why = handed.why
		elif _in_notes():
			why = _write_notes(place, handed.states)
			if why == "" and DirAccess.dir_exists_absolute(saves.folder.path_join(place)):
				await field.delete_saved(saves.folder, place)          # from before the maker chose notes
		else:
			var story := _note_story(handed)
			why = await field.save(saves.folder, place, story.title)
			if why == "" and not saves.write_note(story.id, story, place):
				why = "The battle was saved, but not the note that the Scenarios page needs to find it. Is the disk full?"
			if why == "":
				saves.forget_notes(place)
	if run == _run and not _start.has("others"):
		get_tree().paused = stood
	_saving = false
	if why != "":
		log_line.emit(why)
	told.emit({"m": "saved", "good": why == "", "text": why, "clock": _clock, "slot": place})


# Everything a save in notes has. Where every man stood, what is broken and how much ammunition is left isn't in there.
func _write_notes(place: String, states: Dictionary) -> String:
	var engine: Dictionary = _engine.save()
	return saves.write_notes({"id": str(_start.get("id", "")), "title": _reader.words(_s.get("title", _s.name)), "print": saves.print_of(_written), "start": _start_to_save(),
		"clock": _clock, "from": _moment(engine), "states": states, "windows": _windows, "above": above.call() if above.is_valid() else {}, "seats": engine.seats.keys().filter(func(n): return engine.seats[n] == "player")}, place)


# This moment in the shape that `moment` in story/dry_run.gd gives.
func _moment(engine: Dictionary) -> Dictionary:
	var there := {}
	var began := {}
	for n in _groups:
		var g: Dictionary = group(n)
		if _groups[n].sent:
			began[n] = [g.men_at_start, g.vehicles_at_start]
		if g.men <= 0 and g.vehicles <= 0:
			continue
		var at := _middle_of(n)
		there[n] = {"at": [at.x, at.z], "in": _rides_in(n), "men": g.men, "vehicles": g.vehicles, "men_at_start": maxi(g.men, g.men_at_start), "vehicles_at_start": maxi(g.vehicles, g.vehicles_at_start)}
	var protected := {}
	for p in _people:
		if person(p) != "dead":
			protected[p] = people.how(p)
	return {"clock": _clock, "engine": engine, "groups": there, "dead": _people.keys().filter(func(p): return person(p) == "dead"), "protected": protected, "began": began,
		"said": said_so_far.call() if said_so_far.is_valid() else []}


# The group in whose vehicles this one sits, or "".
func _rides_in(n: String) -> String:
	for other in _groups:
		if other != n and _groups[other].vehicles.any(func(v): return is_instance_valid(v) and field.riders(v).any(func(m): return m in _groups[n].men)):
			return other
	return ""


# Lays the story beside the battle, as it is now, and marks who is who. The game saves both together, so they always fit.
# `handed`: what the other mods had to say, if they were asked already.
func _note_story(handed := {}) -> Dictionary:
	_note_in = 0.0
	if _engine == null or is_ != Is.RUNNING or _adopted or _start.has("others") or not field.no_saving().is_empty():
		return {}
	var story := {"version": saves.VERSION, "title": _reader.words(_s.get("title", _s.name))}
	if _start.get("test") == true:
		story["test"] = true         # what is open in the editor may be gone tomorrow
	else:
		story.merge(_story())
		if handed.is_empty():
			handed = companions.states(_s)
		if handed.why != "":         # the player may save on the game's own page. What is missing then is said on loading
			story["lacks"] = handed.why
		elif not handed.states.is_empty():
			story["states"] = handed.states
		if not _windows.is_empty():
			story["windows"] = _windows
		for p in _people:
			if is_instance_valid(_people[p]):
				_people[p].set_meta(&"scenario_person", p)
		types.note()
	field.note(saves.to_text(story), _generals())
	return story


func _generals() -> Dictionary:
	var out := {}
	for n in _groups:
		if is_instance_valid(_groups[n].general):
			out[n] = _groups[n].general
	return out


func _start_to_save() -> Dictionary:
	var out := {}
	for n in saves.START:
		if _start.has(n):
			out[n] = _start[n]
	return out


func _story() -> Dictionary:
	var there: Dictionary = scenario().get("groups", {})
	var groups := {}
	for n in _groups:
		if not there.has(n):         # the host took it away for good
			continue
		groups[n] = {}
		for x in OF_GROUP:
			groups[n][x] = _groups[n][x]
	var orders := {}
	for n in _orders:
		if there.has(n):
			orders[n] = _orders[n].duplicate(true)
	var last_steps := {}
	for n in _last_steps:
		if there.has(n):
			last_steps[n] = _last_steps[n].at
	var how := {}
	for p in _people:
		how[p] = people.how(p)
	return {"id": str(_start.get("id", "")), "print": saves.print_of(_written), "start": _start_to_save(), "engine": _engine.save(), "clock": _clock,
		"groups": groups, "orders": orders, "last_steps": last_steps, "shells": _shells.duplicate(true), "falling": field.falling(), "coming_down": buildings.coming_down(), "people": how,
		"were": _were.duplicate(true), "seen": noticing.seen(), "fog": field.seen_ground(), "said": said_so_far.call() if said_so_far.is_valid() else [], "above": above.call() if above.is_valid() else {},
		"music_since": _music_since.keys().map(func(t: float) -> Array: return [t, (Time.get_ticks_msec() - _music_since[t]) / 1000.0])}


## Goes on with a scenario from our own save. `message` is a `start` with `slot`.
func go_on(message: Dictionary) -> void:
	if is_ != Is.IDLE:
		return
	if message.get("notes") == true:
		start(message)
		return
	_start = message.duplicate()
	if busy.is_valid() and busy.call() != "":
		return _problem(busy.call())
	is_ = Is.LOADING
	_run += 1
	var run := _run
	report = {}
	told.emit({"m": "loading", "part": "checking", "share": 0.0})
	if not _check():
		return
	if not field.no_saving().is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(field.no_saving()))
		return _problem("This version of Defilade saves battles in another way, so The Scenario Box can't go on from a save yet. An update of the mod is needed.")
	if not await _war_is_saved(run):
		return
	if not war.remember():
		return _problem("Your saved war couldn't be copied first, so nothing was started.")
	_loads = true
	if _s.sides.size() > 2:
		field.note_menu()
	var why: String = maps.begin(_s, _reader.words)
	if why == "":
		why = await field.load_saved(saves.folder, str(message.get("slot", "")))
		# Only now, because the page stays if the save can't even be read.
		if why == "":
			told.emit({"m": "loading", "part": "map", "share": 0.1})
		while field.is_loading():
			await get_tree().process_frame
		if why == "":
			why = field.not_loaded()
	# On other land than the one that was drawn, nothing would be where it should be.
	if not maps.end() and why == "":
		why = "The drawn land of this map couldn't be built."
	_loads = false
	if run != _run:
		return
	if why == "":
		why = await _take_over(saves.from_text(field.noted()))
	if why == "":
		return
	if field.menu_is_up():
		return _problem(why)
	await _give_up(why)


# The player loads a saved battle on the game's own page. If one of our stories is in it, it goes on as well.
func _hear_loading() -> void:
	var now: bool = field.is_loading()
	if now == _hearing:
		return
	_hearing = now
	if now and not _loads:
		_somebody_loads()


func _somebody_loads() -> void:
	# Whether the land is drawn is known only later, and then there is no time to lose.
	maps.get_ready()
	if not is_ in [Is.IDLE, Is.LEAVING]:
		_gone("loaded")
	var text = null
	while field.is_loading() and text == null:
		text = field.coming_story()
		if text == null:
			await get_tree().process_frame
	if text == null or text == "" or is_ != Is.IDLE:
		maps.end()
		return
	var story: Dictionary = saves.from_text(text)
	var found: Dictionary = pack_of.call(story) if pack_of.is_valid() and not story.is_empty() and story.get("test") != true and story.version == saves.VERSION else {}
	_start = story.get("start", {}).merged(found)
	is_ = Is.LOADING
	_run += 1
	var run := _run
	report = {}
	var why: String = found.get("text", "")
	if found.has("pack"):
		_held = ""
		_check(false)
		why = _held
		_held = null
	if why == "":
		why = saves.why_not(story, _s if found.has("pack") else {})
	if why == "" and not war.remember():
		why = "Your saved war couldn't be copied first."
	if why == "":
		why = maps.begin(_s, _reader.words, true)
	while field.is_loading():
		await get_tree().process_frame
	if not maps.end() and why == "":
		why = "The drawn land of this map couldn't be built."
	if run != _run:
		return
	if field.not_loaded() != "":     # the game says why, and shows its own page
		is_ = Is.IDLE
		return
	if why == "":
		why = await _take_over(story)
	if why != "":
		_let_go_of_engine()
		field.give_back()
		types.forget()
		_problem("This saved battle belongs to \"%s\", but its story can't go on. %s You can fight on without goals and talks, or leave and start it anew under Scenarios." % [str(story.get("title", "a scenario")).left(80), why])


# The battle stands on the field, just loaded, and in a pause. Everything of ours is put back as it was. Gives why it can't be, or "".
func _take_over(story: Dictionary) -> String:
	var why: String = saves.why_not(story, _s)
	if why != "":
		return why
	if story.start.get("scenario") != _start.scenario or not _s.get("seats", {}).is_empty() and not _s.seats.has(story.start.get("seat")):
		return "The story in this save is damaged."
	_start.merge(story.start, true)
	why = _with_live(story.engine)
	if why != "":
		return why
	var engine = load_part.call("story/engine.gd").new()
	told.emit({"m": "loading", "part": "placing", "share": 0.8})
	_empty_field()
	_loaded = true
	_engine = engine
	engine.setup(_written, self, _engine_start())
	engine.live_from_save(story.engine.get("live", {}))
	if not engine.is_whole(story.engine) or not _is_ours(story):
		return "The story in this save is damaged."
	var units: Array = field.take_loaded()
	companions.know(units)
	for u in units:
		var n := str(u.get_meta(&"scenario_group", ""))
		if _groups.has(n):
			(_groups[n].men if field.is_man(u) else _groups[n].vehicles).append(u)
	for n in story.groups:
		_groups[n].merge(story.groups[n], true)
		_groups[n].general = field.general_of(n)
	_clock = story.clock
	field.set_clock(_clock)
	_were = story.were
	_shells = story.shells
	_orders = story.orders
	for n in _orders:
		for x in [["gained", _clock], ["closer", _clock], ["nearest", INF], ["fighting", -1]]:        # older saves don't have them
			if typeof(_orders[n].get(x[0])) != typeof(x[1]):
				_orders[n][x[0]] = x[1]
	var last_steps = story.get("last_steps")
	if last_steps is Dictionary:         # older saves don't have it
		for n in last_steps:
			if _groups.has(n) and last_steps[n] is Vector3 and last_steps[n].is_finite():
				_last_steps[n] = {"at": last_steps[n], "left": INF, "since": _clock}
	field.let_fall(story.falling)
	buildings.come_down(story.get("coming_down"))         # older saves don't have it
	for p in story.people:
		_people[p] = null            # who isn't found any more is dead
	for u in units:
		var p := str(u.get_meta(&"scenario_person", ""))
		if _people.has(p) and u.get_meta(&"scenario_group", "") in _groups:
			_people[p] = u
	types.come_back(units)
	for n in _groups:
		if _groups[n].owner == "frozen":
			field.hold_captive(_units(n), _is_prisoner(n))
	for n in _orders:
		if _orders[n]["do"] == "search":
			noticing.look_for(n)
	if "fog" in _s.get("needs", []):
		field.fog_on()
		field.show_seen_ground(story.fog)
	engine.load_state(story.engine)
	noticing.come_back(story.seen)
	# The engine gives orders under way once more. Those that we go on following, or that are answered, are no news.
	for x in _orders.values() + _shells + story.engine.heard:
		_given[int(x.get("id", -1))] = true
	for n in _groups:
		if _groups[n].owner == "ai" and _groups[n].general == null:
			_give_to_ai(n, _groups[n].aim if _groups[n].aim != Vector3.INF else _enemies_of(n))
		if _groups[n].quiet:
			_groups[n].quiet = field.lie_in_wait(_units(n), true)
	if story.has("lacks"):
		return str(story.lacks).left(400)
	var run := _run
	_windows = saves.windows_of(story, _s.get("seats", {}))
	_way_alone()
	why = await companions.ready(_s, _about(), story.get("states", {}), _windows)
	if run != _run:
		return ""                    # the player has left meanwhile
	if why != "":
		return why
	_begun = true
	_paused = get_tree().paused
	is_ = Is.RUNNING
	told.emit({"m": "continued", "clock": _clock, "said": story.said, "above": story.get("above", {})})
	for p in _people:
		if is_instance_valid(_people[p]) and not _people[p].dead:
			people.come_back(p, story.people[p])
	_take_music_since(story.get("music_since"))
	for message in engine.picture():
		_pass_on(_by_the_clock(message))
	ticked.emit(_clock)
	return ""


# Older saves don't have it. Then the music counts by battle time. A time comes back a hair different from a save.
func _take_music_since(all: Variant) -> void:
	if not all is Array:
		return
	for x in all.slice(0, 100):
		if x is Array and x.size() == 2 and x.all(func(n: Variant) -> bool: return n is float and is_finite(n)):
			_music_since[x[0]] = Time.get_ticks_msec() - int(clampf(x[1], 0.0, 360000.0) * 1000.0)


# What the host had changed from above belongs to the scenario of this battle again. Whatever the file says about it is checked
# like a scenario first, and only what came through stays in `saved`, the engine's part of the save.
func _with_live(saved: Dictionary) -> String:
	var live = saved.get("live", {})
	if live is Dictionary and ["in", "out", "now"].all(func(x): return live.get(x, {}) is Dictionary and live.get(x, {}).is_empty()):
		saved.erase("live")
		return ""
	var changes = load_part.call("gods_eye/live_story.gd").new()
	changes.start(load_part, self, words_list)
	var got: Array = changes.check_saved(live, live_source())
	if got[1] != "":
		return got[1]
	saved["live"] = got[0]
	_bring_in(got[0])
	return ""


# What was taken out stays known, as in `live_parts`.
func _bring_in(live: Dictionary) -> void:
	_s = _written.duplicate(true)
	for part in live.get("in", {}):
		_s[part] = _s.get(part, {}).merged(live["in"][part].duplicate(true), true)


# Whether what a save says about groups, orders and people fits this scenario and has the right shape.
func _is_ours(story: Dictionary) -> bool:
	var none := _new_group(_groups.keys()[0]) if not _groups.is_empty() else {}
	for n in story.groups:
		var g = story.groups[n]
		if not _groups.has(n) or not g is Dictionary or not g.keys().all(func(x): return x in OF_GROUP and (typeof(none[x]) == typeof(g[x]) or x == "players")):
			return false
		if not (g.get("players") == null or g.players is bool) or g.get("seat", "") != "" and not _s.get("seats", {}).has(g.seat):
			return false
	for n in story.orders:
		var o = story.orders[n]
		if not _groups.has(n) or not o is Dictionary or not o.has_all(ORDER.keys()) or not ORDER.keys().all(func(x): return typeof(o[x]) == ORDER[x]) \
				or not o.way.all(func(at): return at is Vector3) or o.way.is_empty() != (o["do"] in ["ride", "unload"]) or o.leg < 0 or o.leg >= maxi(1, o.way.size()) \
				or o["do"] == "ride" and not _groups.has(o.vehicle):
			return false
	return story.shells.all(func(x): return x is Dictionary and x.get("id") is int and x.get("until") is float) \
		and story.falling.size() <= MOST_FIRES and story.falling.all(field.is_artillery) \
		and story.people.keys().all(func(p): return _s.get("people", {}).has(p) and story.people[p] is String) \
		and story.were.values().all(func(x): return x is Array and x.size() == 3 and x[0] is Vector3 and x[1] is float and x[2] is bool) \
		and story.said.all(func(x): return x is Dictionary)


# --- The clock ---------------------------------------------------------------------------------

func _process(seconds: float) -> void:
	if is_ == Is.APART:
		if get_tree().paused != _paused:
			_paused = get_tree().paused
			told.emit({"m": "paused", "on": _paused})
		return
	_hear_loading()
	if not is_ in [Is.READY, Is.RUNNING, Is.OVER]:
		return
	if not field.is_open():
		_gone()
		return
	if is_ == Is.READY:
		return
	if _engine != null and _s.get("colours") != "by_side" and not is_above(own_seat()):
		shades.tick(seconds, func(u) -> bool: return not may_choose(u))
	if get_tree().paused != _paused:
		_paused = get_tree().paused
		# Whoever saves a battle lets it stand still first. So the story is ready before the game's own page can be opened.
		if _paused and is_ == Is.RUNNING:
			_note_story()
		told.emit({"m": "paused", "on": _paused})
	if _note_in > 0.0:
		_note_in = 0.0 if not _paused else maxf(0.0, _note_in - seconds)
		if _paused and _note_in == 0.0 and is_ == Is.RUNNING:
			_note_story()
	var now: float = field.clock()
	var passed := now - _clock
	_clock = now
	if passed <= 0.0 or is_ == Is.OVER:
		return
	_listen_to_players()        # before the AI has another thought
	field.step()
	field.only_select(may_choose)
	var stepped := passed
	if _adopted and now >= _next_look:
		_next_look = now + 1.0
		_take_in()
	_follow_orders(passed)
	noticing.tick(passed)
	people.tick(passed)
	buildings.tick()
	while passed > 0.0 and is_ == Is.RUNNING:
		_engine.tick(minf(passed, MOST_STEP))
		passed -= MOST_STEP
		_hand_on()
	if is_ == Is.RUNNING:
		companions.step(now, stepped)
	if _clock >= _sounds_moved + 1.0 or _clock < _sounds_moved:
		_sounds_moved = _clock
		_move_sounds()
	ticked.emit(now)


# A sound at a place that goes along with somebody comes from where they are now.
func _move_sounds() -> void:
	for one in _engine.sounds_that_go_on():
		if one.get("place") is String and _moves(one.place):
			var spot: Variant = _with_spot(one).get("spot")
			if spot != null:
				told.emit({"m": "sound_moves", "to": one.to, "n": one.n, "spot": spot})


# What the engine said since the last time, to the game and to the screens.
func _hand_on() -> void:
	for message in _engine.for_game():
		if not _given.erase(int(message.get("id", -1))):
			_carry_out(message)
	for message in _engine.for_screens():
		_pass_on(message)


func _pass_on(message: Dictionary) -> void:
	if message.get("m") == "end" and war.can_put_back():
		message = message.duplicate()
		message["warning"] = "Your saved war isn't what it was before this scenario. You can have the copy back."
	if message.get("m") in MUSIC and not message.has("gone"):
		_music_since[message.t] = Time.get_ticks_msec()
		if _music_since.size() > 100:
			_music_since.erase(_music_since.keys()[0])
	told.emit(_with_spot(message))
	if message.get("m") == "music" and _clock < 1.0 and _music_since.has(message.t) and music_began.is_valid():
		_music_since[message.t] -= int(music_began.call(message.music) * 1000.0)


# Music goes on while the battle stands still or runs faster. So whoever comes later hears of the real seconds since then.
func _by_the_clock(message: Dictionary) -> Dictionary:
	if message.get("m") in MUSIC:
		for t: float in _music_since:
			if absf(t - message.get("t", INF)) < 0.001:
				message["gone"] = (Time.get_ticks_msec() - _music_since[t]) / 1000.0
	return message


# The screens show goals, words on the map and places to look at where they are. The others in a match don't know the
# places, so where it is goes along. A place that moves is where it is at this moment, and one that is nowhere has no `spot`.
func _with_spot(message: Dictionary) -> Dictionary:
	var aim := []
	match message.get("m"):
		"mark", "look", "sound":
			aim = _aim(message) if message.has("place") or message.has("at") else []
		"goal":
			if message.get("state") == "open":
				aim = _spot_of(str(_s.get("goals", {}).get(message.goal, {}).get("place", "")))
	if aim.is_empty():
		return message
	var out := message.duplicate()
	out["spot"] = [aim[0].x, field.height_at(aim[0]), aim[0].z]
	if message.m == "sound":
		out["radius"] = aim[1]                # inside of its place it is heard in full
	return out


## Whether players have the window of our mod Dismount here (dismount.gd). A skirmish that we only joined is the player's own.
func has_dismount() -> bool:
	return _adopted or is_same(_s.get("dismount"), true)


## Whether this player may choose the man or vehicle.
func may_choose(u) -> bool:
	var n = u.get_meta(&"scenario_group", "")
	return not _groups.has(n) or may_lead(n, str(_start.get("seat", "")))


## Whether the player in this seat may choose the group and give it orders. `players` in a group decides it. Left out,
## it is the player's as long as its owner is `player`. A frozen group is nobody's.
## With others, a group with a seat belongs to whoever sits there. Without a seat it belongs to the whole side.
## So a host without a role, who only leads from above, can't take anybody's units in their own view.
func may_lead(n: String, seat: String) -> bool:
	var g: Dictionary = _groups[n]
	if not _open_to_players(g) or is_above(seat):
		return false
	return g.seat in ["", seat] or not _start.has("others")


## A role that belongs to no side, such as one made for Gods Eye View: whoever has it leads nobody in the ordinary way.
func is_above(seat: String) -> bool:
	return _s.get("seats", {}).has(seat) and str(_s.seats[seat].get("side", "")) == ""


## Whether nobody on the field, or still to come, is this seat's to lead. Without a side that is always so.
func leads_nobody(seat: String) -> bool:
	var side := str(_s.get("seats", {}).get(seat, {}).get("side", ""))
	for n in _groups:
		if side != "" and _groups[n].side == side and _open_to_players(_groups[n]) and _groups[n].seat in ["", seat]:
			return false
	return true


static func _open_to_players(g: Dictionary) -> bool:
	return g.owner != "frozen" and (g.players if g.players is bool else g.owner == "player" or g.lent)


## For somebody who joined: the numbers of the men and vehicles on their side that aren't theirs to lead, for `keep_off` in reins.gd.
func not_theirs(seat: String) -> Dictionary:
	if is_ == Is.APART:
		return _match.not_theirs(seat) if _match != null else {"men": [], "vehicles": []}
	var side: String = _s.get("seats", {}).get(seat, {}).get("side", "")
	var units := []
	for n in _groups:
		if (side == "" or _groups[n].side == side) and not may_lead(n, seat):
			units.append_array(_units(n))
	if not reins.works:
		return {"men": [], "vehicles": []}
	return {"men": reins.numbers(units.filter(field.is_man)), "vehicles": reins.numbers(units.filter(func(u): return not field.is_man(u)))}


## The groups of this seat that the story or the host leads for now, and whether each holds its fire.
func borrowed(seat: String) -> Dictionary:
	if is_ == Is.APART:
		return _match.borrowed(seat) if _match != null else {}
	var side: String = _s.get("seats", {}).get(seat, {}).get("side", "")
	var out := {}
	for n in _groups:
		if _groups[n].lent and _groups[n].side == side and may_lead(n, seat) and not field.able(_units(n)).is_empty():
			out[n] = _groups[n].quiet or _orders.get(n, {}).get("quiet", false)
	return out


# --- What players tell their units -------------------------------------------------------------

# A player's order goes before the story's, where they may lead. Where they may not, it doesn't count: on a computer with the
# Box nobody can choose such a group, but others can be in the match, too.
func _listen_to_players() -> void:
	if not reins.works:
		return
	var stop := Time.get_ticks_usec() + LISTENING
	# Only who is chosen here can have got an order here. The others hear the players who joined.
	for n in field.chosen(&"scenario_group"):
		if _groups.has(n):
			_listen_to(n)
	var all := _groups.keys()
	for i in all.size():
		if Time.get_ticks_usec() > stop:
			return
		_heard_last = (_heard_last + 1) % all.size()      # whoever is left out for lack of time comes first in the next frame
		if _clock >= _told.get(all[_heard_last], {"at": 0.0}).at:
			_listen_to(all[_heard_last])


func _listen_to(n: String) -> void:
	if not _groups[n].sent or _led_by(_groups[n].side) != "players":
		return
	var now: Dictionary = reins.note(_units(n))
	var was = _told.get(n, {}).get("was")
	# The AI would soon tell its men something else, so a player's word has to be heard at once.
	_told[n] = {"at": _clock + (0.0 if _groups[n].owner == "ai" else LISTEN), "was": now}
	if was != null and reins.told_since(was, now):
		_player_spoke(n)


func _led_by(side: String) -> String:
	return str(_s.sides.get(side, {}).get("led_by", "ai"))


func _player_spoke(n: String) -> void:
	var g: Dictionary = _groups[n]
	if not _open_to_players(g):
		_put_back(n)
		_told[n].was = reins.note(_units(n))
		player_refused.emit(n)
		return
	if g.owner != "player":
		_taken(n)
	player_ordered.emit(n)


# The first order of a player takes a group over. The men keep the order they just got, so nothing is said to them.
func _taken(n: String) -> void:
	var g: Dictionary = _groups[n]
	_engine.hear({"m": "taken", "group": n})
	_gunners.erase(n)            # who mans a gun is up to them now
	_drop_order(n, "replaced")
	if g.general != null:
		field.leave_ai(g.general, _units(n))
		g.general = null
		for p in _s.groups[n].get("people", []):
			people.lead(p)
	g.owner = "player"
	g.lent = false
	reins_changed.emit()


# Back to what they were doing, as if nobody had said anything.
func _put_back(n: String) -> void:
	var g: Dictionary = _groups[n]
	reins.let_go(_units(n), g.team)
	if _orders.has(n) and not _orders[n].stands:
		_give(n, _orders[n])
	elif g.owner == "ai":
		_give_to_ai(n, g.aim)
	else:
		field.stay(_units(n))
		if g.quiet:
			field.lie_in_wait(_units(n), true)
		if g.owner == "frozen":
			field.hold_still(_units(n), true)


## For a while the host tells a group something that a player leads. The player may still choose it, and their next order counts.
func lend(n: String, on: bool) -> void:
	if _groups.has(n) and _groups[n].lent != on:
		_groups[n].lent = on
		reins_changed.emit()
	if on:
		still_theirs(n)


func is_lent(n: String) -> bool:
	return _groups.has(n) and _groups[n].lent


## Every group that lies in wait -> whether it has opened fire.
func ambushes() -> Dictionary:
	var out := {}
	for n in _groups:
		if _groups[n].quiet:
			out[n] = has_sprung(n)
	return out


func has_sprung(n: String) -> bool:
	return _groups.has(n) and _groups[n].quiet and field.has_sprung(_units(n))


## The host gave a player's group to somebody else. The battle isn't lost over that when it was their last one.
func still_theirs(n: String) -> void:
	_engine.hear({"m": "lent", "group": n})


## What a player last told a group, as an order that can be given again. Empty if there is nothing left of it to do.
func last_word(n: String) -> Dictionary:
	return reins.last_word(_units(n)) if reins.works and _groups.has(n) else {}


## The order that a group has, once more, because it stands somewhere else now. Whoever has none stays.
func order_again(n: String) -> void:
	if not field.able(_units(n)).is_empty():
		_put_back(n)


## Another aim for a group that the AI leads anyway.
func aim_ai(n: String, at: Vector3) -> void:
	if _groups.has(n) and _groups[n].owner == "ai":
		_groups[n].aim = at
		if _groups[n].general != null:
			field.aim_ai(_groups[n].general, at)


## Who plays on this computer: a seat, "" if the scenario has none.
func own_seat() -> String:
	return str(_start.get("seat", ""))


func seat_of(n: String) -> String:
	return _groups[n].seat if _groups.has(n) else ""


## Whether another player leads this group.
func is_anothers(n: String) -> bool:
	var seat := seat_of(n)
	return seat != own_seat() and seat != "" and seat in others_there()


## The seats that somebody else has.
func others_there() -> Array:
	return _start.others if _start.get("others") is Array else []


func middle_of(n: String) -> Vector3:
	return _middle_of(n)


## The middle of a place, INF if it isn't anywhere.
func place_at(n: String) -> Vector3:
	var spot := _spot_of(n)
	return spot[0] if not spot.is_empty() else Vector3.INF


## Where the nearest enemies of a group are, or where it stands if there are none.
func nearest_enemies(n: String) -> Vector3:
	return _enemies_of(n)


# --- Orders ------------------------------------------------------------------------------------

func _carry_out(message: Dictionary) -> void:
	var n := str(message.get("group", ""))
	var id := int(message.get("id", -1))
	if message.has("group") and not _groups.has(n):
		return _failed(id, "unknown", "There is no group called \"%s\"." % n)
	match str(message.get("m", "")):
		"send":
			_send(n, id, _aim(message) if message.has("at") or message.has("place") else [])
		"order":
			_order(n, message)
		"owner":
			# Without a place, or while it is nowhere, the AI goes for the nearest enemies.
			var goal := _aim(message)
			_set_owner(n, str(message.get("who", "story")), goal[0] if not goal.is_empty() else Vector3.INF)
			if message.get("who") == "player":
				_groups[n].lent = false
				_groups[n].seat = str(message.get("seat", ""))      # and it stays so, for whoever may take it over again
			elif message.get("lent") == true:
				_groups[n].lent = true
			reins_changed.emit()
			_done(id)
		"may_lead":
			_groups[n].players = message.get("on")
			reins_changed.emit()
			_done(id)
		"remove":
			_drop_order(n, "group_gone")
			_take_from_ai(n)
			if before_going.is_valid():
				before_going.call(_units(n))
			field.remove(_units(n))
			for p in _s.groups[n].get("people", []):
				people.go(p)
				_people.erase(p)
				_were.erase(p)
			_were.erase(n)               # taken away isn't fallen: a place around them is nowhere now
			_groups[n] = _new_group(n)
			_done(id)
		"put":
			_set_down(n, id, message)
		"lay_mines":
			var spot := _aim(message)
			if spot.is_empty():
				return _failed(id, "unknown", "\"%s\" isn't anywhere yet." % message.get("place", ""))
			var wanted := int(message.get("count", 1))
			var laid: int = mines.lay(spot[0], spot[1], int(_teams.get(message.get("side"), 0)), wanted) if mines.works else 0
			if laid == 0:
				return _failed(id, "no_room", "This version of Defilade has changed, so no mines were laid." if not mines.works else "There is no room for mines at \"%s\"." % message.get("place", "that point"))
			if laid < wanted:
				log_line.emit("Only %d of %d mines found room at \"%s\"." % [laid, wanted, message.get("place", "that point")])
			_done(id)
		"explode", "fire", "smoke":
			var aim := _aim(message)
			if aim.is_empty():
				return _failed(id, "unknown", "\"%s\" isn't anywhere yet." % message.get("place", ""))
			if _too_much(message.m == "explode"):
				return _failed(id, "unknown", "Too much artillery, smoke or explosions at once, so this one is left out.")
			if message.m == "explode":
				field.explode(aim[0], message.get("size", "medium"))
				_done(id)
			elif message.m == "fire":
				_shells.append({"id": id, "until": field.shell(aim[0], aim[1], message.get("size", "medium"), float(message.get("seconds", 20.0)))})
			else:
				field.smoke(aim[0], aim[1])
				_shells.append({"id": id, "until": _clock + float(message.get("seconds", 0.0))})
		"collapse":
			var spot := _aim(message)
			if spot.is_empty():
				_failed(id, "unknown", "\"%s\" isn't anywhere yet." % message.get("place", ""))
			elif buildings.works and buildings.bring_down(spot[0], spot[1]) > 0:
				_done(id)
			else:
				_failed(id, "unknown", "No building stands at \"%s\"." % message.get("place", "that point"))
		"warn":
			# Only what those who tell it know themselves.
			var known: Array = noticing.known_to(str(message.get("from", "")), str(message.get("about", ""))) if noticing.works else []
			field.tell(_units(n), known.filter(func(x): return field.is_man(x[0])))
			_done(id)
		"protect", "kill", "surrender":
			_change_person(id, message)
		"resupply", "revive":
			var men := _men_called(str(message.get("who", "")))
			if supplies.works and (supplies.fill(men) if message.m == "resupply" else supplies.help_up(men)) > 0:
				_done(id)
			else:
				_failed(id, "unknown", "Nobody of \"%s\" is there for that now." % str(message.get("who", "")))
		"end":
			_done(id)
			_over(message)
		var other:
			log_line.emit("The story engine sent something unknown: %s" % other)
			_failed(id, "unknown", "")


# They stand there at once, with nothing to do yet. The AI goes on for its aim from there, and who is frozen stays frozen.
func _set_down(n: String, id: int, message: Dictionary) -> void:
	var units: Array = field.able(_units(n))
	var spot := _aim(message)
	if spot.is_empty():
		return _failed(id, "unknown", "\"%s\" isn't anywhere yet." % message.get("place", ""))
	if units.is_empty() or not hand.works:
		return _failed(id, "unknown", "Nobody of \"%s\" is there for that now." % n)
	var room := 0.0 if _groups[n].vehicles.is_empty() else 4.0
	var to: Vector3 = field.open_near(spot[0], room)
	if not field.is_open_ground(to, room):
		return _failed(id, "no_room", "There is no room for \"%s\" at \"%s\"." % [n, message.get("place", "that point")])
	_drop_order(n, "replaced")
	var turned: float = message.facing - hand.facing_of(units) if message.has("facing") else 0.0
	hand.put(hand.around(units, to, turned, clampf(spot[1] * 0.8, 6.0, hand.AT_ONCE)))
	for x in _were.values():      # look anew where everybody is, because others may have ridden along
		x[1] = -INF
	_put_back(n)
	_done(id)


func _too_much(explosion: bool) -> bool:
	if not explosion:
		return _shells.size() >= MOST_FIRES
	if absf(_clock - _booms[0]) >= 1.0:
		_booms = [_clock, 0]
	_booms[1] += 1
	return _booms[1] > MOST_FIRES


func _change_person(id: int, message: Dictionary) -> void:
	var who := str(message.get("who", ""))
	if not people.works or not _people.has(who) and not (message.m == "surrender" and (_groups.has(who) or _s.sides.has(who))):
		return _failed(id, "unknown", "\"%s\" isn't on the field." % who)
	var good := true
	match message.m:
		"protect":
			people.protect(who, str(message.get("how", "no")))
		"kill":
			good = people.kill(who)
		"surrender":
			good = people.surrender(_men_called(who)) > 0
	if good:
		_done(id)
	else:
		_failed(id, "unknown", "\"%s\" can't do that now." % who)


# The men of a group or a whole side, or a person.
func _men_called(who: String) -> Array:
	if _people.has(who):
		return [_people[who]]
	var men := []
	for n in _groups:
		if n == who or _groups[n].side == who:
			men.append_array(_groups[n].men)
	return men


func _done(id: int) -> void:
	_engine.hear({"m": "done", "id": id})


func _failed(id: int, why: String, text := "") -> void:
	_engine.hear({"m": "failed", "id": id, "why": why, "text": text})


# `aim` is another place than its own. Empty: its own, also while the other one is nowhere.
func _send(n: String, id: int, aim := []) -> void:
	var fallen := []
	if _groups[n].sent:
		_drop_order(n, "replaced")
		_take_from_ai(n)
		fallen = _groups[n].men.filter(field.may_get_up)
		_groups[n] = _new_group(n)
	var all := _place(n, aim[0] if not aim.is_empty() else Vector3.INF)
	for u in fallen:        # whom a medic helps up belongs to them again. One by one for the same reason as _all_steps in checker.gd
		_groups[n].men.append(u)
	if field.able(_units(n)).is_empty():
		return _failed(id, "no_room", "Nobody of \"%s\" could be placed." % n)
	if not all:
		log_line.emit("Not all of \"%s\" found room." % n)
	_done(id)


func _set_owner(n: String, who: String, at := Vector3.INF) -> void:
	var g: Dictionary = _groups[n]
	if g.owner == "frozen" and who != "frozen":
		field.hold_captive(_units(n), false)
		field.hold_still(_units(n), false)
	if who != "ai":
		_take_from_ai(n)
	var had: String = g.owner
	g.owner = who
	if had == "player" and who != had and reins.works:
		reins.let_go(_units(n), g.team)      # also from squads that the player made out of several groups
	match who:
		"ai":
			_drop_order(n, "replaced")
			_give_to_ai(n, at if at != Vector3.INF else _enemies_of(n))
		"frozen":
			_drop_order(n, "replaced")
			field.stay(_units(n))
			field.hold_still(_units(n), true)
			field.hold_captive(_units(n), _is_prisoner(n))
		_:
			if had != who:
				_drop_order(n, "replaced")
				if _adopted:
					field.keep_from_general(_units(n), true)
				if had in ["ai", "frozen"]:
					field.stay(_units(n))


# Hands up for as long as nobody leads them.
func _is_prisoner(n: String) -> bool:
	return _s.groups[n].get("prisoner", false) == true


func _give_to_ai(n: String, at: Vector3) -> void:
	_take_from_ai(n)
	if not field.able(_units(n)).is_empty():
		_groups[n].general = field.to_ai(_units(n), _groups[n].team, at)
		_groups[n].aim = at
		_groups[n].seated = not field.aboard(_groups[n].men).is_empty()


# The AI takes nobody who sits in a vehicle. So they are handed over again once they are out.
func _hand_over_late() -> void:
	for n in _groups:
		var g: Dictionary = _groups[n]
		if g.owner == "ai" and g.seated and field.aboard(g.men).is_empty():
			_give_to_ai(n, g.aim)


func _take_from_ai(n: String) -> void:
	if _groups[n].general != null:
		field.from_ai(_groups[n].general, _units(n), _groups[n].team)
		_groups[n].general = null
		for p in _s.groups[n].get("people", []):
			people.lead(p)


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
		"left": INF, "since": _clock, "again": false, "out_first": false, "gained": _clock, "look": _clock + LOOK * randf(), "radius": NEAR, "moves": false, "given": _clock,
		"answered": false, "stands": false, "until": INF, "seconds": float(message.get("seconds", SEARCH)), "back": false, "pressed": _clock, "rounds": int(message.get("rounds", 0)),
		"closer": _clock, "nearest": INF, "fighting": -1, "quiet": message.get("quiet") == true}
	var on: Array = field.able(_units(n))
	if on.is_empty():
		return _failed(o.id, "group_gone", "")
	if what == "stop":
		if _groups[n].owner in ["ai", "frozen"]:
			_set_owner(n, "story")
		field.stay(_units(n))
		return _done(o.id)
	if what == "ride" and (not _groups.has(o.vehicle) or field.able(_groups[o.vehicle].vehicles).is_empty()):
		return _failed(o.id, "no_room", "The vehicle isn't there.")
	if message.has("along"):
		for p in _s.places[message.along].path:
			o.way.append(Vector3(p[0], 0.0, p[1]))
		o.leg = _next_point(o.way, field.middle(on))
	elif not what in ["ride", "unload"]:
		var aim := _aim(message)
		if aim.is_empty():
			return _failed(o.id, "unknown", "\"%s\" isn't anywhere yet." % o.place)
		o.way = [aim[0]]
		if what == "patrol":              # there and back to where they are now
			o.way = [field.middle(on), aim[0]]
			o.leg = 1
		o.radius = aim[1]
		o.moves = what != "patrol" and not message.get("at") is Array and _moves(o.place)
	# The AI goes on leading a group it has, with a new aim. What it can't do is done for it.
	# In a skirmish the game's own general doesn't take aims from us.
	if _groups[n].owner == "ai" and (_adopted or not what in ["move", "attack", "hold"]):
		_set_owner(n, "story")
	if _groups[n].owner == "frozen":
		_set_owner(n, "story")
	if what == "search":
		noticing.look_for(n)
	_orders[n] = o
	o["exact"] = what == "move" and message.get("at") is Array
	o.out_first = what != "unload" and not field.aboard(_groups[n].men, _wanted(o)).is_empty()
	# Whoever is to lie in wait where they are already doesn't walk to its middle first.
	if o.quiet and what == "hold" and not o.out_first and o.way.size() == 1 and _groups[n].owner == "story" and _most_are_there(on, o.way[0], o.radius):
		return _arrive(n, o)
	_give(n, o)


func _most_are_there(on: Array, at: Vector3, reach: float) -> bool:
	return on.filter(func(u): return field.flat(u.global_position).distance_to(field.flat(at)) <= reach).size() * 2 > on.size()


# The vehicles they are to sit in.
func _wanted(o: Dictionary) -> Array:
	return _groups[o.vehicle].vehicles if o["do"] == "ride" else []


# Where on a path to begin: the end of the stretch they are nearest to, instead of walking back.
# Whoever is before its first point goes there first.
static func _next_point(way: Array, here: Vector3) -> int:
	var at := Vector2(here.x, here.z)
	var flat := func(i: int) -> Vector2: return Vector2(way[i].x, way[i].z)
	var leg := 0
	var least := INF
	for i in way.size() - 1:
		var on_it := Geometry2D.get_closest_point_to_segment(at, flat.call(i), flat.call(i + 1))
		if at.distance_to(on_it) < least - 0.01:
			least = at.distance_to(on_it)
			leg = i if on_it.is_equal_approx(flat.call(i)) else i + 1
	return leg + 1 if leg < way.size() - 1 and at.distance_to(flat.call(leg)) < NEAR else leg


# Gives the order for the leg that is next, or once more.
func _give(n: String, o: Dictionary) -> void:
	if o.out_first or o["do"] == "unload":
		return field.climb_out(_groups[n].men, _wanted(o))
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
	_last_steps.erase(n)
	if _gunners.erase(n):
		field.leave_guns(_units(n))
	_rise(n)
	field.stop_falling_back(_units(n))
	if _orders.has(n):
		var o: Dictionary = _orders[n]
		_orders.erase(n)
		if o["do"] == "attack":
			field.stop_pushing(_groups[n].men)
		if not o.answered:
			_failed(o.id, why, "")


func _follow_orders(passed: float) -> void:
	_look -= passed
	if _look <= 0.0:
		_look = LOOK
		types.keep()
		_hand_over_late()
		_let_them_finish()
		_man_guns()
		_tend_hidden()
		_call_back()
		if _adopted:
			for n in _groups:
				field.keep_from_general(_units(n), _groups[n].owner != "ai")
		# The game may take a body away before anybody asks for the place around it.
		for n in _around:
			_middle_of(n)
		for x in _shells.filter(func(x): return _clock >= x.until):
			_shells.erase(x)
			_done(x.id)
	# Each order has a time of its own, so that the work is spread. Whoever is left out is next, because
	# those who had their turn aren't due again before the others.
	var stop := Time.get_ticks_usec() + FOLLOWING
	for n in _orders.keys():
		if _clock >= _orders[n].look:
			_orders[n].look = _clock + LOOK
			_follow(n, _orders[n])
			if Time.get_ticks_usec() > stop:
				return


func _follow(n: String, o: Dictionary) -> void:
	var on: Array = field.able(_units(n))
	if on.is_empty():
		return _drop_order(n, "group_gone")
	if o.out_first:
		if field.aboard(_groups[n].men, _wanted(o)).is_empty():
			o.out_first = false
			o.since = _clock
			_give(n, o)
		elif _clock - o.since > STILL:
			_drop_order(n, "stuck")
		return
	if o["do"] in ["ride", "unload"]:
		var vehicles := _wanted(o)
		var walking: Array = field.on_foot(_groups[n].men)
		if o["do"] == "ride" and field.able(vehicles).is_empty():
			_drop_order(n, "no_room")
		elif walking.is_empty() if o["do"] == "ride" else field.aboard(_groups[n].men).is_empty():
			_finish(n, o)
		# Whoever finds no seat stays behind. That doesn't keep the others waiting.
		elif o["do"] == "ride" and not field.coming(walking, vehicles) and field.board(walking, vehicles) == 0:
			if walking.size() < field.able(_groups[n].men).size():
				_finish(n, o)
			else:
				_drop_order(n, "no_room")
		elif _clock - o.since > STILL * (2.0 if o.again else 1.0):
			if o.again:
				_drop_order(n, "stuck")
			else:
				o.again = true
				_give(n, o)
		return
	if o["do"] == "search" and _search(n, o, on):
		return
	if o.moves:
		var spot := _spot_of(o.place)
		if not spot.is_empty() and field.flat(spot[0]).distance_to(field.flat(o.way[0])) > AWAY and _clock - o.given >= FOLLOW:
			o.way = [spot[0]]
			o.given = _clock
			o.since = _clock
			o.gained = _clock
			o.left = INF
			o.stands = false
			_rise(n)
			if _gunners.erase(n):
				field.leave_guns(_units(n))
			_give(n, o)
	if o.stands:
		return
	if o.moves and not o.answered:
		var gap: float = field.flat(field.middle(on)).distance_to(field.flat(o.way[0]))
		if gap < o.nearest - 5.0:
			o.nearest = gap
			o.closer = _clock
		elif _clock - o.closer > CHASE:
			return _drop_order(n, "stuck")
	var last: bool = o.leg == o.way.size() - 1
	var at: Vector3 = o.way[o.leg]
	var reach: float = o.radius if last else NEAR
	_press(n, o, at, reach)
	if _most_are_there(on, at, reach):
		var foes: int = _enemies_in(n, at, reach) if last and o["do"] == "attack" else 0
		if o["do"] == "patrol":
			_turn(n, o)
		elif not last:
			_next_leg(n, o, o.leg + 1)
		elif o["do"] == "search":
			_begin_search(n, o)
		elif foes == 0:
			_arrive(n, o)
		else:
			_share_place(n, o, foes, on.size())
		return
	var left: float = field.flat(field.middle(on)).distance_to(field.flat(at))
	if left < o.left - 5.0:
		o.left = left
		o.since = _clock
		o.gained = _clock
		o.again = false
	elif last and o["do"] in ["move", "hold", "withdraw"] and left <= reach + ALMOST and _clock - o.gained > HALTED:
		_arrive(n, o)
	# The same for an attack once there is nobody left to fight. A few men at the edge of the place would try for minutes to
	# get in, and the attack counted as failed in the end (seen in the real game, December 2026).
	elif last and o["do"] == "attack" and left <= reach + ALMOST and _clock - o.gained > STILL and _enemies_in(n, at, reach + ALMOST) == 0:
		_arrive(n, o)
	else:
		_ask_if_stuck(n, o)


# They have gained no ground. A fight may take its time, but not for ever, or the story would wait for them without end.
# So they are told once more, and if that doesn't help either, the order has failed.
func _ask_if_stuck(n: String, o: Dictionary) -> void:
	if _clock - o.gained <= LONG_FIGHT * (0.5 if o.again else 1.0):
		if _enemy_near(n):
			o.since = _clock
		if _clock - o.since <= STILL:
			return
	_once_more(n, o)


# Most of them are in the place they attack, and so are enemies. That may be the end of the fight, but also a vehicle beside
# a man it can't hit, and that would never end by itself (seen in the real game, December 2026).
func _share_place(n: String, o: Dictionary, foes: int, ours: int) -> void:
	var fighting := foes + ours
	if o.fighting < 0:
		o.closer = _clock
		o.again = false
	if o.fighting < 0 or fighting < o.fighting:
		o.gained = _clock
		o.since = _clock
	o.fighting = fighting
	if _clock - o.closer > CHASE:            # new men come again and again
		_drop_order(n, "stuck")
	elif _clock - o.gained > STANDOFF:
		_once_more(n, o)


func _once_more(n: String, o: Dictionary) -> void:
	# Whoever follows somebody has long been there. They go on trying.
	if o.again and not o.answered:
		return _drop_order(n, "stuck")
	o.again = true
	o.since = _clock
	o.gained = _clock
	_give(n, o)


# The game drops some orders by itself, long before anybody is there.
func _press(n: String, o: Dictionary, at: Vector3, reach: float) -> void:
	var owner_: String = _groups[n].owner
	if owner_ == "ai":
		return
	if o["do"] == "withdraw" and owner_ != "player":
		field.fall_back(_groups[n].men, at, _clock, noticing.is_shot_at(n))
	var again: bool = _clock - o.pressed >= PRESS
	if again:
		o.pressed = _clock
		if owner_ != "player":
			field.drive_on(_groups[n].vehicles, at, reach)
	if o["do"] == "attack":
		var halted: bool = _clock - o.gained > HALTED
		if field.press(_groups[n].men, at, again, owner_ == "player", halted, not _open_to_players(_groups[n])):
			o.pressed = _clock       # the next one only when this storm is over
	elif again and owner_ != "player":
		field.walk_on(_groups[n].men, "WITHDRAW" if o["do"] == "withdraw" else "MOVE", at)


func _next_leg(n: String, o: Dictionary, leg: int) -> void:
	o.leg = leg
	o.since = _clock
	o.gained = _clock
	o.left = INF
	o.again = false
	_give(n, o)


# At a point of the path: to the next one, or back at both ends. A round is there and back.
func _turn(n: String, o: Dictionary) -> void:
	if o.way.size() < 2:
		return _arrive(n, o)
	if o.leg == 0 and o.back:
		o.back = false
		o.rounds -= 1
		if o.rounds == 0:
			return _arrive(n, o)
	elif o.leg == o.way.size() - 1:
		o.back = true
	_next_leg(n, o, o.leg + (-1 if o.back else 1))


# They are there. Now to three points around it, until the time is over.
func _begin_search(n: String, o: Dictionary) -> void:
	var middle: Vector3 = o.way[0]
	var turned := randf() * TAU
	o.way = []
	for i in 3:
		var away := Vector2.from_angle(turned + TAU * i / 3.0) * randf_range(ROUND[0], ROUND[1])
		o.way.append(middle + Vector3(away.x, 0.0, away.y))
	o.moves = false
	o.until = _clock + o.seconds
	_next_leg(n, o, 0)


# True if there is nothing more to do for this order now. A search ends with the time, or with an enemy in sight.
func _search(n: String, o: Dictionary, on: Array) -> bool:
	if _clock >= o.until or noticing.sees(n):
		_arrive(n, o)
		return true
	if o.until == INF:
		return false
	# Not everyone has to get to such a point. The ground may be in the way. But whoever still comes nearer goes on.
	var left: float = field.flat(field.middle(on)).distance_to(field.flat(o.way[o.leg]))
	var near := left < 10.0
	if left < o.left - 1.0 and (not near or o.left >= 10.0):
		o.left = left
		o.since = _clock
	elif _clock - o.since > (PAUSE if near else PAUSE * 3.0):
		_next_leg(n, o, (o.leg + 1) % o.way.size())
	return true


# Whoever holds a place that moves goes on following it. The engine has its answer.
func _arrive(n: String, o: Dictionary) -> void:
	if o["do"] != "hold" or not o.moves:
		return _finish(n, o)
	o.stands = true
	_stay(n, o)
	if not o.answered:
		o.answered = true
		_done(o.id)


func _finish(n: String, o: Dictionary) -> void:
	_orders.erase(n)
	if o.get("exact", false):
		_last_steps[n] = {"at": o.way[-1], "left": INF, "since": _clock}
	elif not o["do"] in ["ride", "unload"]:
		_stay(n, o)
	_done(o.id)


# Nobody holds their fire any more.
func _rise(n: String) -> void:
	_groups[n]["home"] = {}
	if _groups[n].quiet:
		_groups[n].quiet = false
		_groups[n].hiding = {}
		field.lie_in_wait(_units(n), false)


func _stay(n: String, o: Dictionary) -> void:
	if _groups[n].owner != "story":
		return
	var back: bool = o["do"] == "withdraw"
	field.stay(_units(n), back)
	if not o.quiet:
		_groups[n]["home"] = {"at": o.way[-1], "radius": maxf(o.radius, HOME), "next": _clock + BACK, "back": back, "coming": back, "until": _clock + COMING}
	if o["do"] == "hold" and not o.quiet:
		_gunners[n] = {"at": o.way[-1], "radius": o.radius, "next": _clock}
	if o.quiet:
		_groups[n].quiet = field.lie_in_wait(_units(n), true, o.way[-1], o.radius)
		_groups[n].hiding = {"at": o.way[-1], "radius": o.radius, "next": _clock + HIDING, "tries": HIDE_TRIES}
		if not _groups[n].quiet:
			log_line.emit("This version of the game can't let \"%s\" hold their fire. They hold the place all the same." % n)


# Some may have found no hide, or left it for a spot that isn't one. While nobody is near they look for another, and the
# maker reads in the notes how many everybody can see in the end.
func _tend_hidden() -> void:
	if _clock >= _next_slip or _clock < _next_slip - 2.0:      # the clock of a loaded battle is another one
		_next_slip = _clock + 1.0
		for n in _groups:
			if _groups[n].quiet and _groups[n].owner == "story":
				field.keep_hidden(_units(n))
	for n in _groups:
		var h: Dictionary = _groups[n].hiding
		if h.is_empty() or _clock < h.next:
			continue
		var count: Array = field.hidden(_units(n)) if _groups[n].quiet and _groups[n].owner == "story" else [0, 0]
		if count[0] > count[1] and h.tries > 0 and not field.has_sprung(_units(n)) and not _enemy_near(n):
			h.tries -= 1
			h.next = _clock + HIDING
			field.lie_in_wait(_units(n), true, h.at, h.radius, true)
			continue
		_groups[n].hiding = {}
		if count[0] > 0:
			log_line.emit("\"%s\" lies in wait: %d of %d are hidden." % [n, count[1], count[0]])


# After their order some go from cover to cover and never settle (seen in the real game, December 2026: up to 46 m away).
# While no enemy is near, whoever has strayed too far is called back and stays around there.
# Whoever was told to pull back out of a fight mustn't stay behind in it. So they are called with enemies near, too, but only
# from farther away, because around their new place they may look for cover.
func _call_back() -> void:
	for n in _groups:
		var h: Dictionary = _groups[n].home
		if h.is_empty() or _groups[n].owner != "story":
			continue
		if h.get("coming", false):
			if _clock < h.until and field.fall_back(_units(n), h.at, _clock, noticing.is_shot_at(n)):
				continue
			h.coming = false
			h.next = _clock + BACK
			field.stay(_units(n))
		if _clock < h.next:
			continue
		h.next = _clock + BACK
		if not _enemy_near(n):
			field.call_back(_groups[n].men, h.at, h.radius)
		elif h.get("back", false):
			field.call_back(_groups[n].men, h.at, h.radius * 2.0, true)


# Whoever holds a place mans the guns that stand there, also after a gunner has fallen. In a battle that was loaded, those
# who stood at a gun still do, but nobody takes over from them.
func _man_guns() -> void:
	for n in _gunners.keys():
		if not _groups.has(n) or _groups[n].owner != "story":
			_gunners.erase(n)
		elif _clock >= _gunners[n].next:
			_gunners[n].next = _clock + GUNS
			field.man_guns(_groups[n].men, _gunners[n].at, _gunners[n].radius)


# Whoever was sent to a point counts as there from some way off. They still go all the way, and only then are told to stay.
func _let_them_finish() -> void:
	for n in _last_steps.keys():
		var x: Dictionary = _last_steps[n]
		var on: Array = field.able(_units(n))
		if on.is_empty() or _groups[n].owner != "story" or _orders.has(n):
			_last_steps.erase(n)
			continue
		var left: float = field.flat(field.middle(on)).distance_to(field.flat(x.at))
		if left < x.left - 0.5:
			x.left = left
			x.since = _clock
		elif _clock - x.since > STANDS:
			_last_steps.erase(n)
			field.stay(_units(n))


func _enemies_in(n: String, at: Vector3, radius: float) -> int:
	var sum := 0
	for other in _groups:
		if _groups[other].team != _groups[n].team:
			sum += noticing.near(other, at, radius)
	return sum


func _enemy_near(n: String) -> bool:
	var at := _middle_of(n)
	for other in _groups:
		if _groups[other].team != _groups[n].team and at.distance_to(_middle_of(other)) < FIGHT and _were[other][2]:
			return true
	return false


# --- End ---------------------------------------------------------------------------------------

func _over(message: Dictionary) -> void:
	if _adopted:            # a skirmish ends by its own rules
		return
	is_ = Is.OVER
	companions.ended(message)
	field.stop(winner_of(message, _teams), "The scenario is over")


## The team that has won, or -1 for nobody. Where people lead one side, the others win when it loses.
static func winner_of(message: Dictionary, teams: Dictionary) -> int:
	var results: Dictionary = message.get("results", {})
	if results.size() < 2:
		return 0 if message.get("result") == "won" else 1
	var won = results.find_key("won")
	return teams.get(won, -1)


## Why a new beginning can't have the ground that is there: "loaded", because nobody can tell what a loaded battle did to it,
## "down", because something that the story needs was destroyed, or "" if it can.
func again_needs_map() -> String:
	if is_ == Is.APART:                      # a battle out of a save needs one only if it says so
		return _far.needs_map if _far.needs_map != "" else "loaded" if _start.has("slot") and _start.get("notes") != true else ""
	if _loaded:
		return "loaded"
	if is_ == Is.IDLE or not _written.has("places"):
		return ""
	var falls := []
	for place in _to_fall:
		if not _written.places.has(place) or _moves(place):
			falls.append(null)
		else:
			falls.append(_spot_of(place))
	var places := []
	for place in _written.places:
		if not _moves(place) and not _area(place).is_empty():
			places.append(_area(place))
	return "down" if buildings.lost_since(falls, places) else ""


# The places whose buildings the story brings down or asks about, as keys. A blank of an own step is no place that is known.
func _named_to_fall(part: Variant, out: Dictionary) -> Dictionary:
	if part is Dictionary:
		for word in BUILDING_WORDS:
			if part.get(word) is String:
				out[part[word]] = true
	if part is Dictionary or part is Array:
		for inner in (part.values() if part is Dictionary else part):
			_named_to_fall(inner, out)
	return out


# The same scenario from the start, on the ground that is already there.
func _again(fresh := false) -> void:
	var why := again_needs_map()
	if why != "" or fresh:
		return _again_from_the_map(why if why != "" else "wish")
	_start.erase("why_map")
	is_ = Is.LOADING
	field.close_pause_menu()
	_run += 1
	var run := _run
	get_tree().paused = false
	_let_go_of_engine()
	told.emit({"m": "left", "then": "again"})
	mines.take_up()
	_noted = {}                      # from the beginning
	await field.clear(_is_second)
	if run != _run:
		return
	if not field.is_open():
		_gone()
		return
	await _set_up(run)


# Craters go, and what was destroyed stands again. After loading it's the only way, because nobody can tell what the battle did to the ground.
func _again_from_the_map(why: String) -> void:
	var message := _start.duplicate()
	message["why_map"] = why
	message.erase("slot")
	message.erase("notes")
	message["m"] = "start"
	message["same_war"] = true
	await _leave("again")
	if is_ == Is.IDLE:
		start(message)


# For the loading screen: why a new beginning takes this long. Empty for any other start.
func _why_map() -> String:
	return str(_start.get("why_map", ""))


func _leave(then: String) -> void:
	is_ = Is.LEAVING
	field.close_pause_menu()
	_run += 1
	get_tree().paused = false
	_let_go_of_engine()
	land.give_back()
	field.leave()
	await _wait_for_menu()
	_all_left(then)


## The mod is being taken out while the game runs on. Without us a battle has no story and no ending, so it ends here.
## We are freed right afterwards: whatever waits for a later frame doesn't come back.
func let_go() -> void:
	if _adopted:
		return release()
	if is_ == Is.IDLE:
		return
	if is_ == Is.APART:
		_leave_apart("menu")
	is_ = Is.LEAVING
	_run += 1
	get_tree().paused = false
	log_line.emit("The scenario was ended, because the mod is being reloaded or switched off.")
	_let_go_of_engine()
	land.give_back()
	field.leave()
	types.forget()
	if war.can_put_back():
		log_line.emit("Your saved war isn't what it was before this scenario. A copy is in %s." % ProjectSettings.globalize_path(war.copies))


# The player left through the game's own menu, or the game ended the battle.
func _gone(then := "menu") -> void:
	if _adopted:
		return release()
	if is_ in [Is.IDLE, Is.LEAVING]:
		return
	is_ = Is.LEAVING
	_run += 1
	log_line.emit("The battle was ended from outside.")
	_let_go_of_engine()
	land.give_back()
	field.give_back()
	await _wait_for_menu()
	_all_left(then)


func _wait_for_menu() -> void:
	for i in 600:
		if field.menu_is_up() or field.is_loading():
			field.menu_as_before()
			return
		await get_tree().process_frame


func _all_left(then: String) -> void:
	types.forget()
	_groups = {}
	_orders = {}
	_last_steps = {}
	_gunners = {}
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
	_keys.end()
	shades.let_go()
	companions.left()
	if alone_ends.is_valid() and not _start.has("others"):
		alone_ends.call()
	if _engine != null:
		report = _engine.report()
		report["log"] = _engine.what_happened()
		# For the maker: what the triggers that never ran still waited for. Asked only while the battle is there to answer.
		if _start.get("test") == true and field.is_open():
			report["waited"] = {}
			for n in report.never_ran.slice(0, MOST_WAITED):
				report.waited[n] = _engine.why_not(n)
			report.merge(_who_fell(report))
		_engine.let_go()
	_engine = null


# How many of the players' men are left, group by group, and who stood in the places that they had to hold and lost.
func _who_fell(of: Dictionary) -> Dictionary:
	var fell := {}
	var there := {}
	for n in _groups:
		if _s.sides.get(_groups[n].side, {}).get("led_by") == "players":
			var now: Dictionary = group(n)
			if now.men_at_start > 0 or now.vehicles_at_start > 0:
				fell[n] = [now.men, now.men_at_start]
	for goal in of.goals:
		var about: Dictionary = _s.goals.get(goal, {})
		if of.goals[goal] == "failed" and about.get("do") == "hold" and there.size() < MOST_WAITED:
			var ours: String = about.get("side", _s.sides.keys().filter(func(side: String) -> bool: return _s.sides[side].get("led_by") == "players")[0])
			there[goal] = _groups.keys().filter(func(n: String) -> bool: return _groups[n].side != ours and int(inside(n, about.place)) > 0)
	return {"fell": fell, "there": there}


# Something went wrong after the map was on its way: back to the menu first, then say why.
## Loading made no step for minutes, so something the game or we wait for never comes.
func give_up_waiting() -> void:
	if is_ == Is.LOADING:
		_give_up("Loading stood still for minutes, so it was given up. Try it again. If it happens again, press Options and copy the report for us.")


func _give_up(text: String) -> void:
	is_ = Is.LEAVING
	_run += 1
	_let_go_of_engine()
	if _is_second:                   # the window has to hear why before the line to it is gone. Then it leaves, and that ends this program
		return _problem(text)
	land.give_back()
	field.leave()
	await _wait_for_menu()
	_problem(text)


func _problem(text: String, found := []) -> void:
	if _held != null:
		_held = text if found.is_empty() else "%s %s" % [text, found[0].text if found[0] is Dictionary else str(found[0])]
		return
	is_ = Is.IDLE
	_run += 1
	log_line.emit(text)
	told.emit({"m": "problem", "text": text, "found": found, "pack": _start.get("pack", ""), "scenario": _start.get("scenario", "")})
