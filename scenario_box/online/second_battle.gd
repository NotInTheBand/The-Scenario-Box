extends Node
## In the second program: the battle of a scenario without a window of its own. It carries what battle.gd says to the player's window
## and what they press back (docs/second-program.md), over the way between windows and the battle (docs/way.md).
## There is one window that may do everything, because it is the player's own. In a match the others' windows are there, too, and only
## that one is told what battle.gd says: it passes on to each of them what is for them (second_match.gd).

signal left_alone()                 # the window doesn't come back: this program has nobody left

const FROM_WINDOW := ["begin", "save", "answer", "skip", "call", "pace", "music_ran", "seat", "again"]     # what battle.gd may hear from there
const ALONE := 270.0                 # seconds without the player's window, then this program ends. The game does it after four minutes, if nobody at all is linked
const MOST_SENT := 500               # words that are kept for a window whose line broke
const CLOCK := 0.1                   # seconds between two words about the time

var battle                           # battle.gd
var joining                          # joining.gd: begins the way and everything that uses it
var way                              # its way_battle.gd
var log_line := Callable()
var match_                           # second_match.gd in a match with others, otherwise null
var eye                              # gods_eye/mode.gd over here, or null
var signs                            # online/gods_eye.gd: puts into a message what isn't in the files of the others
var carrier                          # carrier.gd: what mods that play along say to their part in the window, or null
var was_helped := Callable()         # whether something was changed from above

var _start := {}
var _seal := ""
var _good := false                   # the scenario could be read
var _without := 0.0
var _here := false                   # the window is there, and the battle has begun to be set up
var _begun := false                  # and everybody else is in, or isn't waited for any longer
var _sent := []                      # what was said last, [number, message] each, for a window that comes, or comes back
var _n := 0
var _follows := false                # the window has got everything until now, so it gets what comes
var _waits := false
var _next := 0.0
var _may_save := false
var _needs_map := ""                 # what the window has heard about it, see `again_needs_map` in battle.gd
var _next_ask := 0.0
var _said := []                      # what the window's pause page shows of the talks, for a save


func setup(battle_, joining_) -> void:
	battle = battle_
	joining = joining_
	way = joining.battle
	joining.add(self)
	way.came.connect(_came)
	battle.told.connect(_told)
	battle.ticked.connect(_ticked)
	battle.said_so_far = func() -> Array: return _said


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# Everybody but the player's own window: the others in a match, and nobody without one.
func _who_is(id, own: bool) -> Dictionary:
	var one: Dictionary = match_.who_is(id, own) if match_ != null else {}
	return {} if one.get("leader") == true else one


# The player's own window. The way takes only the one for it that knows the secret behind the seal (docs/way.md). If it never comes, the
# game ends this program after four minutes.
func _own_window() -> Dictionary:
	if match_ != null:
		return match_.who_is(match_.leader(), false)
	return {"seat": str(_start.get("seat", "")), "side": _side(), "name": "", "leader": true}


## From joining.gd.
func battle_begins(way_, _scenario: Dictionary) -> void:
	way_.door("battle", _asked)
	if match_ != null:
		match_.send = _say
		match_.begin_battle(way_, null)


## Other mods that play along have their part in the battle here, and theirs in the window over there. `carrier_`: for what they send
## to each other. `line`: game/wire.gd, of which it gets only the player's own window. What only a window can do for them is asked of it.
func let_mods_in(carrier_, line) -> void:
	carrier = carrier_
	carrier.wire = OurWindowOnly.new()
	carrier.wire.line = line
	carrier.wire.who = way.own_window
	carrier.mods = battle.companions
	carrier.present = func() -> Dictionary: return {0: str(_start.get("seat", ""))}
	carrier.name_of = func(_id: int) -> String: return ""
	battle.companions.carrier = carrier
	battle.companions.wants_save.connect(func() -> void: _told({"m": "mod_saves"}))
	battle.companions.wants_to_go.connect(func(to: Dictionary) -> void: _told({"m": "mod_goes", "to": to}))


## The line to the one window that has shown the secret of this battle, whoever else has found this program.
class OurWindowOnly extends RefCounted:
	var line                             # game/wire.gd
	var who: Callable                    # () -> its number in the match, 0 while it isn't there
	func open(heard: Callable) -> String:
		return line.open(func(peer: int, bytes: PackedByteArray) -> void:
			if peer == who.call():
				heard.call(peer, bytes))
	func is_open() -> bool: return line.is_open()
	func close() -> void: line.close()
	func peers() -> Dictionary:
		var own: int = who.call()
		return {own: 0} if own != 0 and line.peers().has(own) else {}
	func send(peer: int, bytes: PackedByteArray, sure: bool) -> void: line.send(peer, bytes, sure)
	func number_of(one) -> int: return line.number_of(one)
	func unit(number: int) -> Object: return line.unit(number)


## Before the game loads the map: what the window handed over (second.gd).
func prepare(hand: Dictionary) -> void:
	_seal = str(hand.get("seal", ""))    # without one nobody is its window
	_start = hand.get("start", {}) if hand.get("start") is Dictionary else {}
	if match_ != null and hand.get("people") is Dictionary:
		match_.take(hand.people)
	_good = battle.prepare_second(_start)
	set_process(true)


func _side() -> String:
	return str(battle.scenario().get("seats", {}).get(str(_start.get("seat", "")), {}).get("side", ""))


func _process(seconds: float) -> void:
	joining.tick(seconds)
	if carrier != null:
		carrier.tick(seconds)
	if not _here and battle.second.window_is_in():
		_here = true
		if signs != null:
			signs.begin(battle.scenario())
		if carrier != null:
			carrier.begin(battle.companions.wanted(battle.scenario()).keys(), false, true)
		joining.begin_battle(battle.scenario(), _who_is, false, {"seal": _seal, "who": _own_window})
	if not _here:
		return
	# Nothing begins before the player's window has shown itself, and nothing goes on for ever without it.
	_without = _without + minf(seconds, 1.0) if _window() == 0 else 0.0
	if _without > ALONE:
		_without = 0.0
		left_alone.emit()
	if not _begun and _window() == 0:
		return
	if match_ != null:
		if not _begun and not battle.second.others_are_in():
			if not _waits:
				_waits = true
				_told({"m": "loading", "part": "players", "share": 0.5})
			return
		match_.tick_battle(seconds)
	if not _begun:
		_begun = true
		if _good:
			battle.begin_second()


# A line to the window stands, for the first time or once more. What was on its way when the old one broke is lost, and only the window
# knows what it has. So it asks ("battle.since"), and until then it gets nothing.
func _came(who: int) -> void:
	if who == _window():
		_follows = false


# The number of the player's own window, 0 while it isn't there.
func _window() -> int:
	var all: Dictionary = way.windows()
	for who in all:
		if all[who].get("leader") == true:
			return who
	return 0


func _told(message: Dictionary) -> void:
	if message.get("m") == "paused":
		return                         # the window knows it before we do
	if signs != null:
		message = signs.dress(message)
	if message.get("m") == "left" and message.get("then") == "again":
		_begin_anew()
	if message.get("m") == "end":
		_ask_for_map()                 # the closing screen has a button for it
	message = _plain(message)
	if message.get("m") == "end" and was_helped.is_valid() and was_helped.call():
		message["helped"] = true
	_say(message)


# Whether "Play again" can be done on this ground. The window asks for it in words, before anybody presses.
func _ask_for_map() -> void:
	if match_ != null:
		return                         # with others it goes on from the lobby
	var now: String = battle.again_needs_map()
	if now != _needs_map:
		_needs_map = now
		_say({"m": "needs_map", "why": now})


func _say(message: Dictionary) -> void:
	_n += 1
	_sent.append([_n, message])
	if _sent.size() > MOST_SENT:
		_sent.pop_front()
	if _follows:
		_send(_sent[-1])


func _send(one: Array) -> void:
	way.tell(_window(), "battle.told", {"n": one[0], "told": one[1]})


# The battle begins once more on the same ground. The way, its seal and the window's place on it stay.
func _begin_anew() -> void:
	_said = []
	_next = 0.0
	_may_save = false
	_needs_map = ""
	_next_ask = 0.0
	if signs != null:
		signs.begin(battle.scenario())
	if carrier != null:                  # it ended with the last battle, and the mods talk from the moment on at which they are asked
		carrier.begin(battle.companions.wanted(battle.scenario()).keys(), false, true)


# Colours and points of the engine don't go over the way as they are. Nothing that a screen reads has any, but a list in a save may.
static func _plain(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var out := {}
			for key in v:
				out[str(key)] = _plain(v[key])
			return out
		TYPE_ARRAY:
			return v.map(_plain)
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return v
		TYPE_STRING_NAME:
			return str(v)
		TYPE_VECTOR3:
			return [v.x, v.y, v.z]
		TYPE_COLOR:
			return v.to_html()
	return null


func _ticked(time: float) -> void:
	if time >= _next or time < _next - 1.0:
		_next = time + CLOCK
		way.hint(_window(), "battle.clock", {"time": time})
		if battle.may_save() != _may_save:
			_may_save = not _may_save
			_told({"m": "may_save", "yes": _may_save})
	if time >= _next_ask:
		_next_ask = time + 2.0
		_ask_for_map()


func _asked(who: Dictionary, what: String, with: Dictionary, _ticket) -> Dictionary:
	if who.get("leader") != true:
		return way.no("not_yours", "Only the player at this battle's own window can do that.")
	match what:
		"battle.people":
			if match_ != null:
				match_.take(with)
			return {"ok": true}
		"battle.since":
			if not (with.get("n") is int or with.get("n") is float):
				return way.no("wrong", "The battle doesn't know this.")
			_follows = true
			for one in _sent:
				if one[0] > with.n:
					_send(one)
			return {"ok": true}
		"battle.called":
			if eye != null:
				eye.hear_call(with)
			return {"ok": true}
		"battle.hear":
			var message = with.get("message")
			if not message is Dictionary or not message.get("m") in FROM_WINDOW:
				return way.no("wrong", "The battle doesn't know this.")
			if with.get("said") is Array:
				_said = with.said.filter(func(x) -> bool: return x is Dictionary)
				for x in _said:              # they came as text
					if x.get("colour") is String:
						x["colour"] = Color.from_string(x.colour, Color.WHITE)
			if message.m == "again":
				if match_ != null or not battle.can_again():
					return way.no("later", "It can't begin anew here now.")
				message = {"m": "again"}.merged({"level": message.level} if message.get("level") is String else {})
			battle.hear(message)
			return {"ok": true}
	return way.no("wrong", "The battle doesn't know this.")
