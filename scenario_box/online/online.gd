extends Node
## Puts the parts of playing together into one: the lobby (game/lobby.gd), what happens in it (room.gd), sending (send/),
## the story for everyone (story.gd) and a match on another computer (game/joined.gd). main.gd talks to this one only.

signal window(message: Dictionary)   # for the window: lobbies, room, out, note
signal start(message: Dictionary)    # the host's battle: pack, scenario, seat, seats, chosen, and slot of the save it goes on from, or ""
signal joined(message: Dictionary)   # a match on another computer: loading, in, left, problem, and "entering" with pack, scenario, seat
signal show(message: Dictionary)     # the host's story, for the screens here
signal clock(time: float)            # battle time of the host, for the screens here
signal to_engine(message: Dictionary)
signal arrived                       # in a lobby of ours, also by an invitation
signal log_line(text: String)
signal aside(text: String)           # something the player should know in the middle of a battle
signal said_before(lines: Array)     # what was said in the host's battle while this player wasn't there
signal silent(on: bool)              # the host's story has fallen silent, or goes on

const SHOW_EVERY := 0.25
const SEAL := "sbx_way"              # a mark beside each player: by this a battle in a second program knows their window (docs/way.md)
const SILENCE := 30.0                # seconds without a word from the host until the player hears of it
const SILENT := 12.0                 # the host tells its battle time at least every 10 seconds

var wanted := true                    # the player's switch in Options
var works := false
var why_not := ""

var lobby
var room
var story
var eye                              # gods_eye.gd: Gods Eye View with others
var match_                           # game/joined.gd
var second_match                     # second_match.gd: the host's battle runs in a second program. null if it runs here
var carrier                          # carrier.gd: what mods that play along say to each other
var store
var open_pack: Callable              # (folder) -> reader or null, with what may be missing in it
var battle                           # battle.gd
var page_of := func(_id: String) -> int: return 0     # a mod's page on Nexus Mods, 0 for unknown

var _view := {}
var _known := false
var _next := 0.0
var _clock := 0.0                    # what the host said last, how fast its battle runs, and how long ago that was
var _speed := 0.0
var _heard := 0.0
var _job: RefCounted                 # the check of a pack that a host sent, or of one of ours for their lobby
var _quiet := false                  # the player has been told that nothing comes
var _ended := false                  # the story came to its end, so nobody wonders why the battle is over
var _why := ""                       # why it is over, for the window that opens afterwards
var _stopped := false                # the host has had enough of waiting for the others
var _here := false                   # the host knows that this computer is in the battle
var joining                          # joining.gd: the way between windows and battle, null while its switch is off
var road                             # story_road.gd: the story over that way, null while it goes through the notes
var person_of: Callable              # (the battle's number for somebody) -> how the lobby knows them, 0 for nobody
var number_in_battle: Callable       # the other way round: (how the lobby knows them) -> the battle's number, below 1 for nobody
var _eye_mode: Node                  # gods_eye/mode.gd of this computer
var _plays := {}                     # the scenario of somebody else's battle, until the mods that play along have heard of it
var _guest_in := {}                  # the same, for as long as we are in there


## `mine_with`: (id) -> folders of packs with it.
func setup(load_part: Callable, battle_: Node, words_list: Dictionary, store_, open_pack_: Callable, mine_with: Callable, version: String) -> bool:
	var parts := {}
	for path in ["game/lobby.gd", "game/joined.gd", "online/room.gd", "online/cast.gd", "online/same.gd", "online/story.gd", "online/gods_eye.gd", "online/notes.gd", "online/carrier.gd", "game/wire.gd", "send/parcel.gd", "send/letters.gd", "send/giver.gd",
			"send/taker.gd", "send/steam_line.gd", "gods_eye/agreement.gd", "gods_eye/rights.gd", "gods_eye/limits.gd", "online/way_switch.gd", "format/check_job.gd", "manager/link.gd"]:
		parts[path] = load_part.call(path)
		if not parts[path] is GDScript:
			return false
	battle = battle_
	store = store_
	open_pack = open_pack_
	lobby = parts["game/lobby.gd"].new()
	lobby.field = battle.field
	add_child(lobby)
	match_ = parts["game/joined.gd"].new()
	match_.field = battle.field
	match_.war = battle.war
	match_.maps = battle.maps
	match_.land = battle.land
	match_.lobby = lobby
	match_.told.connect(_match_told)
	match_.log_line.connect(log_line.emit)
	add_child(match_)
	room = parts["online/room.gd"].new()
	room.lobby = lobby
	room.parcels = parts["send/parcel.gd"]
	room.letters = parts["send/letters.gd"]
	room.line = parts["send/steam_line.gd"].new()
	room.notes = parts["online/notes.gd"].new()
	room.notes.lobby = lobby
	room.notes.letters = room.letters
	room.notes.clock = _clock_told
	room.giver = parts["send/giver.gd"].new()
	room.giver.letters = room.letters
	room.taker = parts["send/taker.gd"].new()
	room.taker.letters = room.letters
	room.taker.parcels = room.parcels
	room.taker.store = store
	room.taker.check = func(folder: String, scenario: String, absent: Array) -> String:
		# Whoever asks anew doesn't need the answer from before.
		room.taker.stop_check.call()
		var job = parts["format/check_job.gd"].new()
		_job = job
		job.begin(folder, absent, words_list, load_part)
		while not job.is_done():
			await get_tree().process_frame
		if job.stopped:
			return "nobody waited for the check"
		var r = job.reader
		job.close()                 # `_job` keeps it until the next one
		for f in r.found:
			if f.level == "error" and not f.get("goes_on", false) and (not f.file.begins_with("scenarios/") or f.file.get_file().get_basename() == scenario):
				return "%s: %s" % [f.file, f.text]
		return "" if r.scenarios.has(scenario) else "the scenario isn't in it"
	room.taker.stop_check = func() -> void:
		if _job != null:
			_job.stop()
			_job = null
	room.same = parts["online/same.gd"].new()
	room.cast = parts["online/cast.gd"].new()
	room.eye = parts["gods_eye/agreement.gd"].new()
	room.eye.lobby = lobby
	room.eye.known = parts["gods_eye/rights.gd"].PARTS
	room.eye_of = parts["gods_eye/rights.gd"].allowed
	room.eye_role = parts["gods_eye/rights.gd"].of_role
	parts["gods_eye/rights.gd"].limits = parts["gods_eye/limits.gd"]
	room.eye_limits = parts["gods_eye/rights.gd"].told
	room.others_too = parts["online/way_switch.gd"].ON
	room.manager = parts["manager/link.gd"]
	room.page_of = func(id: String) -> int: return page_of.call(id)
	room.open_pack = open_pack
	room.mine_with = mine_with
	room.sides_of = battle.teams_of
	room.box_version = version
	room.said.connect(_room_said)
	story = parts["online/story.gd"].new()
	story.post = room.notes.post
	story.picture = func() -> Array: return battle.picture()
	story.seat_of = room.seat_of
	eye = parts["online/gods_eye.gd"].new()
	eye.story = story
	eye.battle = battle
	eye.late_of = room.notes.waits
	eye.name_of = room.name_of
	eye.host_name = room.host_name
	eye.number_of = room.number_of
	story.calls.connect(eye.hear_call)
	story.dress = eye.dress
	story.more = eye.whole
	story.show.connect(_story_shows)
	story.answer.connect(to_engine.emit)
	carrier = parts["online/carrier.gd"].new()
	carrier.wire = parts["game/wire.gd"].new()
	carrier.wire.field = battle.field
	carrier.mods = battle.companions
	carrier.present = story.present
	carrier.name_of = func(id: int) -> String: return host_name() if id == 0 else room.name_of(id)
	carrier.names = room.names
	carrier.log_line = log_line.emit
	battle.companions.carrier = carrier
	if parts["online/way_switch.gd"].ON and not _add_way(load_part, parts["game/wire.gd"]):
		return false
	lobby.entered.connect(func() -> void:
		log_line.emit("In a lobby of The Scenario Box, as %s." % ("its host" if lobby.i_am_host() else "a guest"))
		room.enter()
		_view = {}
		_next = 0.0
		arrived.emit())
	lobby.left.connect(_left)
	lobby.failed.connect(func(why: String) -> void: window.emit({"m": "note" if is_in() else "out", "text": why}))
	lobby.match_is_open.connect(room.match_open)
	return true


# What the host's story has for the screens here.
func _story_shows(message: Dictionary) -> void:
	if eye.hear(message):
		return
	if message.get("m") == "end":
		_ended = true
	if not match_.hear(message):
		show.emit(message)


# The way between the windows and the battle, for whatever uses it in a match (joining.gd).
func _add_way(load_part: Callable, wire: GDScript) -> bool:
	var script = load_part.call("online/joining.gd")
	if not script is GDScript:
		return false
	var made = script.new()
	if not made.setup(load_part, func() -> Object:
			var w = wire.new()
			w.kind = wire.WAY
			w.field = battle.field
			return w):
		return false
	made.log_line = log_line.emit
	made.window.show_seal = func(seal: String) -> void:
		if is_guest():
			lobby.set_my_mark(SEAL, seal)
	joining = made
	var mods = load_part.call("game/mod_way.gd")
	if mods is GDScript:                 # other mods use the way through their door
		var their_way = mods.new()
		their_way.object_of = battle.companions.taking_part
		their_way.why_not = battle.saves.why_not_plain
		their_way.log_line = log_line.emit
		battle.companions.way = their_way
		made.add(their_way)
	if load_part.call("online/way_switch.gd").STORY:
		var script_ = load_part.call("online/story_road.gd")
		var made_ = script_.new() if script_ is GDScript else null
		if made_ == null or not made_.setup(load_part, story.get_script()):
			return false
		made_.story = story
		made_.time = battle.time
		made_.to_engine.connect(to_engine.emit)
		made_.show.connect(_story_shows)
		made_.said_before.connect(said_before.emit)
		made_.refused.connect(aside.emit)
		made.add(made_)
		road = made_
	battle.alone_begins = _begin_alone
	battle.alone_ends = _end_alone
	carrier.spent = made.battle.spent    # one limit for all that is ours, mods included
	person_of = func(who: int) -> int: return joining.person(who) if joining != null else 0
	number_in_battle = func(id: int) -> int: return joining.battle.number_of(id) if joining != null else -1
	var apart = load_part.call("online/second_match.gd")
	if apart is GDScript:                # without it such a battle runs in the window
		battle.match_begins = func() -> RefCounted:
			second_match = apart.new()
			second_match.signs = eye
			second_match.me = str(lobby.me())
			second_match.list = _who_is_in
			second_match.called.connect(_called_over_there)
			return second_match
	return true


# A battle that nobody else is in gets the way, too, so that whatever uses it has only one way to ask. Its only window is the one here.
func _begin_alone(scenario: Dictionary) -> void:
	if joining == null:
		return
	joining.begin_battle(scenario, func(_id: int, own: bool) -> Dictionary:
		var seat: String = battle.own_seat()
		return {"seat": seat, "side": str(battle.scenario().get("seats", {}).get(seat, {}).get("side", "")), "name": "", "leader": true} if own else {})


func _end_alone() -> void:
	if joining != null:
		joining.end()


# For a battle in a second program: everybody in the lobby, whether they are in the battle, and what they may do from above.
func _who_is_in() -> Dictionary:
	var there: Dictionary = story.present()
	var sides: Dictionary = battle.scenario().get("seats", {})
	var people := {}
	for id in [lobby.me()] + room.others():
		var own: bool = id == lobby.me()
		var seat: String = room.seat_of(id)
		people[str(id)] = {"seat": seat, "side": str(sides.get(seat, {}).get("side", "")), "name": room.parcels.shown(room.name_of(id), 40), "team": room.team_for(id),
			"in": own or there.has(id), "leader": own, "eye": room.eye_rights(id), "seal": "" if own else lobby.mark_of(id, SEAL).left(64)}
	return {"people": people, "calls": eye.others(0)}


# Somebody with Gods Eye View over there looks after a call, or wants no more of them.
func _called_over_there(message: Dictionary) -> void:
	if message.get("do") == "take":
		eye.take_call(int(message.get("who", -1)), room.parcels.shown(str(message.get("by", "")), 40))
	elif message.get("do") == "mute":
		eye.mute(int(message.get("who", -1)), message.get("on") == true)


# Who somebody in our match is, for the way. {} for those who aren't in the battle (yet).
func _who_is(id: int, own: bool) -> Dictionary:
	if own:
		id = lobby.me()
	elif not story.present().has(id):
		return {}
	var seat: String = room.seat_of(id)
	return {"seat": seat, "side": str(battle.scenario().get("seats", {}).get(seat, {}).get("side", "")), "name": room.parcels.shown(room.name_of(id), 40), "leader": own}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Looks once whether this version of the game has all it takes. Without it, only playing together is off.
func look() -> String:
	if not wanted and not is_in():
		works = false
		why_not = "Playing together is switched off in Options."
		lobby.rest()
		return why_not
	var lost: Array = lobby.missing()
	works = lost.is_empty()
	why_not = "" if works else "This version of Defilade has changed, and The Scenario Box can't play together in it yet. An update of the mod is needed."
	if not works:
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
	lobby.set_process(works)
	return why_not


## The player's switch. Off counts at once, or as soon as they are out of the lobby they are in.
func use(on: bool) -> void:
	wanted = on
	if on:
		lobby.set_process(true)          # it looks by itself whether this version of the game has all it takes
	_rest()


func _rest() -> void:
	if not wanted and not is_in():
		lobby.rest()


## The mods that run: [{"id", "name", "version", "folder"}]. Once is enough, because they can't change while the game runs.
func know_mods(mods: Array) -> void:
	if not _known:
		_known = true
		room.same.begin(mods)


## The window is new and knows nothing yet.
func show_again() -> void:
	_view = {}
	_next = 0.0


func is_in() -> bool:
	return lobby.ours != 0


## In a match with others, or on the way into one.
func is_playing() -> bool:
	return is_in() and room.running


## In somebody else's battle now.
func is_guest() -> bool:
	return match_.is_ == match_.Is.IN


func is_host() -> bool:
	return lobby.i_am_host()


## What the others know the host by.
func host_name() -> String:
	return room.host_name()


## Whether somebody may use Gods Eye View in this match, 0 for whoever sits here, otherwise the battle's number for them: for
## gods_eye/rights.gd. A number that nobody has gets nothing, never what the one who sits here has.
func eye_rights(who := 0) -> Dictionary:
	if who == 0:
		return room.eye_rights()
	var id: int = person_of.call(who) if person_of.is_valid() else 0
	return room.eye_rights(id) if id > 0 else {"why": "They aren't in this battle.", "may": [], "can_ask": false}


## The host asks everybody in the battle for it.
func ask_eye(parts: Array) -> String:
	return room.ask_eye(parts)


## The scenario in use, which must not be cleaned up.
func busy() -> Array:
	return [room.taker.parcel.print.left(16)] if not room.taker.parcel.is_empty() else []


# --- From the window ----------------------------------------------------------------------------------------------

func hear(message: Dictionary) -> void:
	if not wanted and not is_in():
		return
	match message.m:
		"find":
			lobby.find(func(rows: Array) -> void: window.emit({"m": "lobbies", "list": room.listed(rows)}))
		"open":
			room.open(message.pack, message.scenario, message.kind, message.get("eye", false), str(message.get("slot", "")))
		"choose":
			room.choose(message.pack, message.scenario, str(message.get("slot", "")))
		"from_start":
			room.from_the_start()
		"join":
			lobby.join(message.lobby)
		"leave_lobby":
			lobby.leave()
		"invite":
			lobby.invite()
		"say":
			lobby.say(message.text)
		"sit":
			room.sit(message.seat, message.get("picks", {}))
		"cast":
			var full: String = room.cast_do(message)
			if full != "":
				window.emit({"m": "note", "text": full})
		"level":
			room.set_level(message.level)
		"who_picks":
			room.pick_by_host(message.by_host)
		"ready_mark":
			room.set_ready(message.on, message.get("eye", false), message.get("to"))
		"eye_parts":
			room.want_eye(message.parts)
		"eye_who":
			if message.has("seat"):
				room.give_eye_to_role(str(message.seat), message.get("on") == true)
			else:
				var not_now: String = room.give_eye(int(message.get("number", -1)), message.get("on") == true)
				if message.get("on") != true and is_playing():
					_eye_is_lost(room.id_of(int(message.get("number", -1))))
				if not_now != "":
					window.emit({"m": "note", "text": not_now})
		"eye_answer":
			room.answer_eye(message.yes, message.get("to"))
		"start_together":
			var why: String = room.start()
			if why != "":
				window.emit({"m": "note", "text": why})
		"get":
			room.taker.yes(message.media, message.get("to"))
		"get_not":
			room.taker.no()
		"get_media":
			room.taker.get_media()
		"go_in":
			room.go_in()
		"remove":
			var no: String = room.remove(message.number)
			if no != "":
				window.emit({"m": "note", "text": no})
		"compare_mods":
			room.share_mods()
	_next = 0.0


## Gods Eye View of this computer (gods_eye/mode.gd). The others hear when the host is in there.
func watch(mode: Node) -> void:
	mode.others = eye.others
	mode.take_call = eye.take_call
	mode.mute = eye.mute
	eye.agreed = func() -> bool: return is_host() and room.eye_is_on()
	eye.called.connect(func(message: Dictionary) -> void:
		if is_apart():
			joining.window.ask("battle.called", message)
		else:
			mode.hear_call(message))
	_eye_mode = mode
	mode.showed.connect(_eye_showed)
	if battle.has_signal("reins_changed"):
		battle.connect("reins_changed", eye.look_soon)


# The desk of the battle (gods_eye/battle_desk.gd), which does what people at other windows ask for. null while nobody but the
# host can have the mode.
func _desk():
	return _eye_mode.get("desk") if is_instance_valid(_eye_mode) else null


# Somebody went up or came down, whoever it was. The sign names them.
func _eye_showed(on: bool) -> void:
	var desk = _desk()
	if is_apart():                       # the battle over there says it, see `_process`
		return
	if desk == null or not number_in_battle.is_valid():
		return eye.showed(on, _eye_mode.used)
	eye.showed(_eye_mode.is_open(), _eye_mode.used)
	for id in story.present():
		var who: int = number_in_battle.call(id)
		if who > 0:
			eye.showed_for(id, desk.is_in(who), false)


# The host has taken it from somebody: their view closes at once, and what they led goes back. Without this the desk would find
# out by itself a few seconds later.
func _eye_is_lost(id: int) -> void:
	var desk = _desk()
	var who: int = number_in_battle.call(id) if id > 0 and number_in_battle.is_valid() else 0
	if desk != null and who > 0:
		desk.lost(who, "The host has taken Gods Eye View back for now. What you placed stays.")


## For the closing screen: the names of all who changed the battle from above. [] if it was nobody but the host.
func helped_by() -> Array:
	if is_apart():
		var them: Array = second_match.changed_by()
		return them.map(func(id: int) -> String: return room.parcels.shown(eye.host_name.call() if id == lobby.me() else room.name_of(id), 40)).slice(0, 8) if them.any(func(id: int) -> bool: return id != lobby.me()) else []
	var desk = _desk()
	var who: Array = desk.changed_by.keys() if desk != null and desk.get("changed_by") is Dictionary else []
	if not who.any(func(w): return w > 0):
		return []
	return who.map(func(w): return room.parcels.shown(eye.host_name.call() if w == 0 else desk.name_of.call(w), 40)).slice(0, 8)


# --- Battle ---------------------------------------------------------------------------------------------------------

## The host's battle, before it is started. `seats`: those of the others who are expected.
func begin_host(scenario: Dictionary, seats: Array) -> void:
	_why = ""
	story.begin(scenario)
	eye.begin(scenario)
	story.expected = seats.duplicate()
	carrier.begin(battle.companions.wanted(scenario).keys(), false)
	if joining != null:
		joining.begin_battle(scenario, _who_is)


## Whether the host's battle may be set up: the others are in, or the game doesn't wait any longer.
func may_go_on() -> bool:
	return not is_in() or lobby.match_runs()


## Why the host's battle doesn't have to wait any longer: the game gave up opening the match, so nobody will ever be in.
func broke_off() -> String:
	if _stopped:
		return "You stopped waiting, so the battle wasn't started."
	return "The match couldn't be opened for the others. The lobby is still there, so you can try again." if is_in() and lobby.state() == "open" else ""


## The host doesn't want to wait for the others any longer, and not to play without them either.
func stop_waiting() -> void:
	_stopped = true


## What the engine says. False if it isn't for the player at this computer.
func pass_on(message: Dictionary, seat: String, seats: Dictionary) -> bool:
	if not story.tells():
		return story.is_for_side(message, seats, seat)
	story.pass_on(message)
	if road != null:
		road.pass_on(message)
	return story.is_for(message, seat)


func choose(ask: int, choice: int) -> void:
	if road != null and road.hears():
		return road.window.choose(ask, choice)
	story.choose(ask, choice)


func call_for(what: String) -> void:
	if road != null and road.hears():
		return road.window.call_for(what)
	story.call_for(what)


## Whether the host's battle runs in a second program.
func is_apart() -> bool:
	return second_match != null and battle.is_ == battle.Is.APART


## The host's battle is over, or didn't begin.
func battle_over() -> void:
	_no_way()
	second_match = null
	carrier.end()
	story.end()
	eye.end()
	lobby.end_match()
	if is_host():
		room.match_over()


func leave_match() -> void:
	_no_way()                        # while the line still stands, so that the battle hears that we go by our own will
	match_.leave()


## The mod is being taken out while the game runs on: out of the match and out of our lobby.
func let_go() -> void:
	_no_way()
	leave_match()
	_no_mods()
	if joining != null:
		joining.let_go()
		joining = null
		road = null
	lobby.end_match()
	lobby.leave()
	room.leave()


func _match_told(message: Dictionary) -> void:
	if message.m == "in":
		_here = false
		_heard = 0.0
		if joining != null:
			battle.field.is_guest()          # otherwise only maps with something of the maker's on them count as open here
			joining.begin_window(_guest_in)
	if message.m in ["left", "problem"]:
		# For the report, without what the game or the host said: there can be names in it.
		log_line.emit("A match together is over: " + ("nobody got in." if message.m == "problem" else "the story had ended." if _ended else "the player left." if message.why == "" else "the connection ended."))
		message = message.duplicate()
		message["why"] = _reason(message)
		_why = ""
		_no_way(message.why)
		_no_mods()
		story.end()
		eye.end()
		lobby.end_match()
		room.match_over()
	joined.emit(message)


# In words for the player. What the game or the host said comes from another computer.
func _reason(message: Dictionary) -> String:
	var said: String = room.parcels.shown(str(message.get("why", "")), 160)
	if message.m == "problem":
		if _why != "":
			return _why
		return message.text if said == "" else "The match of the host couldn't be joined. You can try it again. The game says: %s" % said
	if said == "" or _ended:
		return _why
	return "The host has ended the battle." if said == "The match is over." else "You are out of the battle. The game says: %s" % said


## Why the lobby went away during the battle that is over now, or "". Only once.
func last_words() -> String:
	var why := _why
	_why = ""
	return why


## On the way into somebody else's battle, but not there yet.
func is_going() -> bool:
	return match_.is_ == match_.Is.GOING


func _clock_told(time: float, speed: float) -> void:
	_clock = time
	_speed = speed
	_heard = 0.0


func _room_said(message: Dictionary) -> void:
	match message.m:
		"problem":
			window.emit({"m": "note" if is_in() else "out", "text": message.text})
		"play_host":
			log_line.emit("A match together begins, as its host.")
			_stopped = false
			start.emit(message)
		"play_guest":
			var r = open_pack.call(message.pack)
			var s: Dictionary = r.for_play(message.scenario) if r != null else {}
			if s.is_empty():
				room.match_over()
				window.emit({"m": "note", "text": "This scenario can't be read any more."})
				return
			story.begin(s, lobby.host())
			eye.begin(s, str(message.seat))
			joined.emit({"m": "entering", "pack": message.pack, "scenario": message.scenario, "seat": message.seat})
			log_line.emit("A match together begins, as a guest.")
			_ended = false
			_quiet = false
			_why = ""
			_plays = s
			_guest_in = s
			match_.go(s, r.words)
		"heard":
			story.hear(message.from, message.message)


# In somebody else's battle, once the map is as it should be. The mods over there have begun, or are about to.
func _with_mods() -> void:
	var s := _plays
	_plays = {}
	var ids: Array = battle.companions.wanted(s).keys()
	if ids.is_empty():
		return
	carrier.begin(ids, true)
	for text in await battle.companions.guest_ready(s, room.about_match()):
		log_line.emit(text)
		aside.emit(text)


# Out of somebody else's battle. They hear first that nobody is there any more, then that it is over.
func _no_mods() -> void:
	_plays = {}
	carrier.end()
	battle.companions.left()


# Whoever uses the way hears that it is over while everything is still there.
func _no_way(why := "") -> void:
	_guest_in = {}
	if joining != null:
		joining.end(why)
		if lobby.mark_of(lobby.me(), SEAL) != "":
			lobby.set_my_mark(SEAL, "")


func _left(why: String) -> void:
	# The host's battle goes on without the others. Then `_process` finds their seats empty.
	if not story.tells():
		story.end()
		eye.end()
	if why != "" and room.running:
		_why = why
		aside.emit(why)
	room.leave()
	_view = {}
	log_line.emit("Out of the lobby.")
	_rest.call_deferred()            # the lobby is still in the middle of leaving
	window.emit({"m": "out", "text": why})


func _process(seconds: float) -> void:
	if story.tells():
		story.tick_host(seconds, battle.time(), room.in_battle() if is_playing() else [])
		eye.tick_host(seconds, story.present())
		if is_apart():
			var up: Array = second_match.up()
			eye.showed(lobby.me() in up, second_match.used())
			for id in story.present():
				eye.showed_for(id, id in up, false)
	if is_guest():
		eye.tick_guest(seconds)
		if not _plays.is_empty() and match_.is_ready():
			_with_mods()
	carrier.tick(seconds)
	if joining != null:
		joining.tick(seconds)
	if not is_in():
		return
	room.tick(seconds, is_playing())
	if is_playing() and is_host():
		room.notes.set_time(battle.time())
		room.battle_goes_on(battle.time())
	elif is_guest():
		if not _here and match_.is_ready():
			_here = story.here()
		# Between two news from the host the clock goes on by itself, but not for ever: the host may have fallen silent.
		_heard += seconds
		clock.emit(_clock + _speed * minf(_heard, SILENT))
		if _quiet != (_heard > SILENCE):
			_quiet = not _quiet
			log_line.emit("Nothing comes from the host's story." if _quiet else "The host's story goes on.")
			silent.emit(_quiet)
	_next -= seconds
	if _next <= 0.0:
		_next = SHOW_EVERY
		var now: Dictionary = room.view()
		if now != _view:
			_view = now
			window.emit({"m": "room", "view": now})
