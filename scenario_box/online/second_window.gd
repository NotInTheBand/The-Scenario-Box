extends Node
## In the player's window, while their battle runs in a second program (docs/second-program.md). battle.gd has one of these then and
## hands on what it is told, so the rest of the Box needn't know where a battle runs.
## The window is a guest of the battle, like a player who joined a friend's (game/joined.gd), only that it may decide everything.

signal told(message: Dictionary)     # what battle.gd says over there
signal ticked(battle_time: float)
signal left(why: String)             # the battle is over for this window. "" if the player left

const SILENCE := 60.0                # seconds until a battle that says nothing at all is given up

var guest                            # joined.gd
var way                              # way_window.gd
var field
var log_line := Callable()
var may_save := false

var _on := false
var _silent := 0.0                   # seconds without a word of it at the beginning, -1 once there was one
var _ours := false                   # we said ourselves that it's over


func setup(load_part: Callable, battle) -> bool:
	var parts := {}
	for path in ["game/joined.gd", "online/way_window.gd", "online/way_line.gd", "game/wire.gd"]:
		parts[path] = load_part.call(path)
		if not parts[path] is GDScript:
			return false
	field = battle.field
	guest = parts["game/joined.gd"].new()
	guest.field = field
	guest.war = battle.war
	guest.maps = battle.maps
	guest.land = battle.land
	guest.told.connect(_guest_told)
	guest.log_line.connect(battle.log_line.emit)
	add_child(guest)
	way = parts["online/way_window.gd"].new()
	way.line_script = parts["online/way_line.gd"]
	way.wire = parts["game/wire.gd"].new()
	way.wire.kind = way.wire.WAY
	way.wire.field = field
	listen()
	return true


func listen() -> void:
	way.news.connect(_news)
	way.hinted.connect(func(what: String, with: Dictionary) -> void:
		if what == "battle.clock" and with.get("time") is float:
			ticked.emit(with.time))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## The game has brought the window into the battle, and the map stands.
func begin(scenario: Dictionary, second) -> void:
	_on = true
	_ours = false
	guest.take(scenario, second)


## The way to the battle.
func start() -> void:
	_on = true
	may_save = false
	_silent = 0.0
	way.begin()


func is_on() -> bool:
	return _on


func leave() -> void:
	_ours = true
	guest.leave()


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
	way.tick(seconds)
	if _silent >= 0.0 and _on:
		_silent += minf(seconds, 1.0)
		if _silent > SILENCE:
			_silent = -1.0
			told.emit({"m": "problem", "text": "The program of this battle doesn't answer. Try it again."})


func _guest_told(message: Dictionary) -> void:
	match message.m:
		"in":
			start()
		"left", "problem":
			_on = false
			way.end()
			left.emit("" if _ours else str(message.get("why", "")))


func _news(what: String, with: Dictionary) -> void:
	if what != "battle.told" or not _on or not with.get("m") is String:
		return
	_silent = -1.0
	if with.m == "may_save":
		may_save = with.get("yes") == true
	elif not guest.hear(with):
		told.emit(with)
