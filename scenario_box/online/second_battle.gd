extends Node
## In the second program: the battle of a scenario without a window of its own. It carries what battle.gd says to the player's window
## and what they press back (docs/second-program.md), over the way between windows and the battle (docs/way.md).
## There is one window, and it may do everything, because it is the player's own.

const FROM_WINDOW := ["begin", "save", "again", "answer", "skip", "call", "pace"]     # what battle.gd may hear from there
const LONG := 330.0                  # seconds for the map and the window, before it is given up
const CLOCK := 0.1                   # seconds between two words about the time

var battle                           # battle.gd
var way                              # way_battle.gd
var log_line := Callable()

var _start := {}
var _good := false                   # the scenario could be read
var _here := false                   # the window is there, and the battle has begun to be set up
var _kept := []                      # what was said before the window was there
var _waited := 0.0
var _next := 0.0
var _may_save := false
var _said := []                      # what the window's pause page shows of the talks, for a save
var _music := {}                     # piece -> seconds it had run when the briefing ended


func setup(battle_, way_, wire) -> void:
	battle = battle_
	way = way_
	way.wire = wire
	# Whoever is connected to this program is its one window: the game lets nobody else in.
	way.who_is = func(_id, own: bool) -> Dictionary: return {} if own else {"seat": str(_start.get("seat", "")), "side": _side(), "name": "", "leader": true}
	way.door("battle", _asked)
	way.came.connect(_came)
	battle.told.connect(_told)
	battle.ticked.connect(_ticked)
	battle.said_so_far = func() -> Array: return _said
	battle.music_began = func(piece: String) -> float: return float(_music.get(piece, 0.0))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Before the game loads the map: what the window handed over (second.gd).
func prepare(hand: Dictionary) -> void:
	_start = hand.get("start", {}) if hand.get("start") is Dictionary else {}
	_good = battle.prepare_second(_start)
	set_process(true)


func _side() -> String:
	return str(battle.scenario().get("seats", {}).get(str(_start.get("seat", "")), {}).get("side", ""))


func _process(seconds: float) -> void:
	way.tick(seconds)
	if _here or not battle.second.window_is_in():
		return
	_here = true
	way.begin()
	if _good:
		battle.begin_second()


# A line to the window stands, for the first time or once more.
func _came(who: int) -> void:
	for message in _kept:
		way.tell(who, "battle.told", message)
	_kept = []


func _told(message: Dictionary) -> void:
	if message.get("m") == "paused":
		return                         # the window knows it before we do
	message = _plain(message)
	if way.windows().is_empty():
		_kept.append(message)
	else:
		way.tell("everyone", "battle.told", message)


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
		way.hint("everyone", "battle.clock", {"time": time})
		if battle.may_save() != _may_save:
			_may_save = not _may_save
			_told({"m": "may_save", "yes": _may_save})


func _asked(who: Dictionary, what: String, with: Dictionary, _ticket) -> Dictionary:
	if who.get("leader") != true:
		return way.no("not_yours", "Only the player at this battle's own window can do that.")
	match what:
		"battle.hear":
			var message = with.get("message")
			if not message is Dictionary or not message.get("m") in FROM_WINDOW:
				return way.no("wrong", "The battle doesn't know this.")
			if with.get("said") is Array:
				_said = with.said.filter(func(x) -> bool: return x is Dictionary)
				for x in _said:              # they came as text
					if x.get("colour") is String:
						x["colour"] = Color.from_string(x.colour, Color.WHITE)
			if with.get("music") is Dictionary:
				_music = with.music
			battle.hear(message)
			return {"ok": true}
	return way.no("wrong", "The battle doesn't know this.")
