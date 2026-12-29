extends Node
## In the player's window, while their battle runs in a second program (docs/second-program.md). battle.gd has one of these then and
## hands on what it is told, so the rest of the Box needn't know where a battle runs.
## The window is a guest of the battle, like a player who joined a friend's (game/joined.gd), only that it may decide everything.

signal told(message: Dictionary)     # what battle.gd says over there
signal ticked(battle_time: float)
signal left(why: String)             # the battle is over for this window. "" if the player left

const SILENCE := 60.0                # seconds until a battle that says nothing at all is given up
const ANEW := 15.0                   # and until a battle that was asked to begin anew, and doesn't, is started the slow way
const PATIENCE := 330.0              # and until one is that said something, but isn't ready. The game waits four minutes for others

var guest                            # joined.gd
var joining                          # joining.gd: the way there, and everybody else who uses it
var way                              # its way_window.gd
var field
var log_line := Callable()
var may_save := false
var needs_map := ""                  # why "Play again" would need a new map, see `again_needs_map` in battle.gd
var match_                           # second_match.gd in a match with others, otherwise null
var time := 0.0                      # battle time, as it was last heard

var _on := false
var _scenario := {}
var _silent := 0.0                   # seconds without a word of it at the beginning, -1 once it is ready
var _spoke := false
var _anew := Callable()              # the battle was asked to begin anew: what to do if it doesn't
var _n := 0                          # number of the last thing it told
var _follows := false                # it has heard from which number on we need what it tells
var _wait := 0.0                     # seconds until we say that once more
var _ours := false                   # we said ourselves that it's over


func setup(load_part: Callable, battle, joining_) -> bool:
	var script = load_part.call("game/joined.gd")
	if not script is GDScript or joining_ == null:
		return false
	field = battle.field
	guest = script.new()
	guest.field = field
	guest.war = battle.war
	guest.maps = battle.maps
	guest.land = battle.land
	guest.told.connect(_guest_told)
	guest.log_line.connect(battle.log_line.emit)
	add_child(guest)
	listen(joining_)
	return true


func listen(joining_) -> void:
	joining = joining_
	way = joining.window
	way.news.connect(_news)
	way.opened.connect(func() -> void:
		_follows = false
		_wait = 0.0)
	way.hinted.connect(func(what: String, with: Dictionary) -> void:
		# While it is being set up, a time can only be a late one of the battle before.
		if _on and what == "battle.clock" and _silent < 0.0 and with.get("time") is float:
			time = with.time
			ticked.emit(with.time))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## The game has brought the window into the battle, and the map stands. `with_others`: second_match.gd, if it is a match.
func begin(scenario: Dictionary, second, with_others = null) -> void:
	_on = true
	time = 0.0
	match_ = with_others
	_ours = false
	_scenario = scenario
	guest.take(scenario, second)


## The way to the battle.
func start() -> void:
	_on = true
	may_save = false
	needs_map = ""
	_silent = 0.0
	_spoke = false
	_anew = Callable()
	_n = 0
	_follows = false
	_wait = 0.0
	joining.begin_window(_scenario, true)
	if match_ != null:
		match_.begin_window(way)


func is_on() -> bool:
	return _on


func leave() -> void:
	_anew = Callable()
	_ours = true
	guest.leave()


## The same scenario from the start, on the ground that both have already. `otherwise` is called if the battle can't, or doesn't answer.
## Until it says "left" the last one may still speak, and what it says isn't for the screens any more.
func again(message: Dictionary, otherwise: Callable) -> void:
	if _anew.is_valid() or _silent >= 0.0:           # it is at that already
		return
	_anew = otherwise
	may_save = false
	_silent = 0.0
	way.ask("battle.hear", {"message": _plain(message)}, func(answer: Dictionary) -> void:
		if answer.get("ok") != true and _on:
			_not_anew(str(answer.get("why", ""))))


func _not_anew(why: String) -> void:
	if _anew.is_valid():
		var otherwise := _anew
		_anew = Callable()
		log_line.call("The battle doesn't begin anew in its own program, so it is loaded once more. " + why)
		otherwise.call()


# The last battle is gone over there, and everything of it goes here.
func _begin_anew() -> void:
	_anew = Callable()
	_silent = 0.0
	_spoke = true
	time = 0.0
	may_save = false
	needs_map = ""
	guest.begin_anew()


## For the battle over there, as `hear` in battle.gd. What it does about it comes back as something it tells.
func hear(message: Dictionary, with := {}) -> void:
	way.ask("battle.hear", _plain(with.merged({"message": message})), func(answer: Dictionary) -> void:
		if answer.get("ok") != true and _on:
			log_line.call("The battle didn't take \"%s\": %s" % [message.get("m"), answer.get("why", "")]))


# Colours don't go over the way as they are.
static func _plain(v: Variant) -> Variant:
	if v is Dictionary:
		var out := {}
		for key in v:
			out[str(key)] = _plain(v[key])
		return out
	if v is Array:
		return v.map(_plain)
	return v.to_html() if v is Color else v


func where(what: String, n: String):
	return guest.where(what, n)


func _process(seconds: float) -> void:
	if not _on:
		return
	if match_ != null and way.is_on():
		match_.tick_window(seconds)
	_wait -= seconds
	if not _follows and _wait <= 0.0 and way.state().open:
		_wait = 1.0
		way.ask("battle.since", {"n": _n}, func(answer: Dictionary) -> void:
			_follows = _follows or answer.get("ok") == true)
	if _silent >= 0.0 and _on:
		_silent += minf(seconds, 1.0)
		if _anew.is_valid():
			if _silent > ANEW:
				_not_anew("It didn't answer.")
		elif _silent > (PATIENCE if _spoke else SILENCE):
			_silent = -1.0
			told.emit({"m": "problem", "text": "The program of this battle doesn't answer. Try it again."})


func _guest_told(message: Dictionary) -> void:
	match message.m:
		"in":
			start()
		"left", "problem":
			_on = false
			_scenario = {}
			joining.end("" if _ours else str(message.get("why", "")))
			left.emit("" if _ours else str(message.get("why", "")))


func _news(what: String, all: Dictionary) -> void:
	if what != "battle.told" or not _on or not all.get("told") is Dictionary or not (all.get("n") is int or all.get("n") is float):
		return
	var with: Dictionary = all.told
	if all.n <= _n or not with.get("m") is String:     # it came already, before the line broke
		return
	_n = int(all.n)
	if with.m == "left" and with.get("then") == "again":
		_begin_anew()
	elif _anew.is_valid():
		return
	_spoke = true
	if with.m == "loading":                # it gets on
		_silent = 0.0
	if with.m in ["ready", "continued", "problem"]:
		_silent = -1.0
	if with.m == "may_save":
		may_save = with.get("yes") == true
		return
	if with.m == "needs_map":
		needs_map = str(with.get("why", ""))
		return
	if match_ != null and match_.hear(with):
		return
	if not guest.hear(with):
		told.emit(with)
