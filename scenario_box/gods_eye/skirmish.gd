extends Node
## Gods Eye View in a normal skirmish. Alone it just works. With others it's held back like every mod for one player: DefiladeSE says that
## the match is online. Only everybody's yes changes that answer, and it isn't us who ask: a mod manager does that in the lobby, for
## those who have it in a window, for the others in chat. docs/gods-eye.md, "In a normal skirmish", has what is said between the two.

signal changed

const ASK := "lobby_part"
const ANSWER := "lobby_part_is"
const USE := "lobby_part_use"         # so that the others see it, too
const MOD := "scenario_box"
const PART := "gods_eye"
const LOOK_EVERY := 0.25
const ASK_EVERY := 3.0               # as long as nobody answers
const GRACE := 3.5                   # seconds until no answer means that nobody is there who asks
const WHY := {
	"changed": "Defilade has changed, and Gods Eye View needs an update of The Scenario Box before it works in skirmishes again.",
	"nothing": "There is no skirmish here.",
	"three": "Gods Eye View can't handle battles with three sides yet.",
	"other": "Gods Eye View works in skirmishes and scenarios, not here.",
	"elsewhere": "This match runs on another player's PC. Only that player could use Gods Eye View.",
	"nobody_asks": "With others in the match, Gods Eye View needs everybody's yes. Defilade Mod Management asks them in the lobby, and it isn't at work here.",
	"not_wanted": "With others in the match, Gods Eye View needs everybody's yes. Switch it on in the lobby next time, and they are asked.",
	"alone": "A match from a lobby counts as online, also when nobody else is in it. To use Gods Eye View by yourself, start a skirmish from the main menu.",
	"not_all": "Not everybody in this match has said yes to Gods Eye View. Back in the lobby they can still do that.",
	"second": "This battle runs in a second program, where Gods Eye View can't reach it. In the F9 menu, let DefiladeSE run battles in a single process, then start again.",
	"second_mode": "This battle runs in a second program, where Gods Eye View can't reach it. Choose Gods Eye View on the page where you start a skirmish, then start a new one.",
}
const STATES := ["none", "wait", "yes", "no", "on", "off"]

var normal: RefCounted               # game/normal.gd
var solo: RefCounted                 # solo.gd: what is going to happen in a skirmish alone
var works := false

var _mode: Node
var _api
var _wanted := false                 # for this lobby
var _lobby := 0
var _said := {}                      # the last answer of whoever asks the others
var _shown := {}
var _next_look := 0.0
var _silent := 0.0                   # seconds in this lobby without an answer
var _next_ask := 0.0


func setup(mode: Node, api) -> void:
	_mode = mode
	_api = api
	normal = mode.load_part.call("game/normal.gd").new()
	normal.field = mode.field
	solo = mode.load_part.call("gods_eye/solo.gd").new()
	solo.setup(normal, api, mode.get("settings"))
	if api != null:
		api.on(ANSWER, _hear)
		mode.showed.connect(func(on: bool) -> void:
			if normal.lobby() != 0:
				api.emit(USE, {"mod": MOD, "part": PART, "on": on}))
	works = missing().is_empty()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func missing() -> Array:
	return normal.missing()


# Any mod can send this, so only what we know of it is taken.
func _hear(answer) -> void:
	if not works or not answer is Dictionary or not answer.get("mod") is String or answer.mod != MOD or not answer.get("part") is String or answer.part != PART or not answer.get("state") is String or not answer.state in STATES:
		return
	_look_at_lobby()
	_said = {"state": answer.state, "why": answer.why.left(200) if answer.get("why") is String else "",
		"yes": clampi(answer.yes, 0, 99) if answer.get("yes") is int else 0, "all": clampi(answer.all, 0, 99) if answer.get("all") is int else 0}
	_look_around()


# --- What the mode asks ------------------------------------------------------------------------

## A normal skirmish runs that the mode could be for. Not for a player whose window only shows another one's battle.
func is_here() -> bool:
	if not works or normal.battle() not in ["skirmish", "three"]:
		return false
	return not normal.only_shown() or normal.lobby() == 0 or normal.about_lobby().here


## Why the mode can't be used in this skirmish now, in words for the player. "" if it can.
func why() -> String:
	if not works:
		return WHY.changed
	match normal.battle():
		"":
			return WHY.nothing
		"three":
			return WHY.three
		"other":
			return WHY.other
	var about: Dictionary = normal.about_lobby()
	if not about.is_empty() and not about.here:
		return WHY.elsewhere
	# DefiladeSE calls a match online from the moment the first one has joined. Whoever is still on the way counts already.
	var coming: bool = not about.is_empty() and about.people > 1 and _said.get("state") != "on"
	if _api == null or _api.is_online_mp() or coming:
		if not about.is_empty() and about.people < 2:
			return WHY.alone
		if _said.is_empty():
			return WHY.nobody_asks
		return WHY.not_wanted if not _wanted else WHY.not_all
	if normal.only_shown():
		return WHY.second_mode if solo.can_choose() else WHY.second
	return ""


## This skirmish is the player's own, but it runs in a second program.
func is_far() -> bool:
	return is_here() and is_alone() and normal.only_shown()


## What the player reads who presses the key in such a battle.
func look_far() -> Dictionary:
	return {"place": "far", "state": "far" if solo.can_choose() else "far_old", "names": "", "can": solo.can_choose()}


## The player chose for skirmishes alone: Gods Eye View, or the second program.
func choose(view: bool) -> void:
	solo.choose(view)
	_look_around()


## Whether anybody else is in this skirmish.
func is_alone() -> bool:
	return normal.lobby() == 0 and not (_api != null and _api.get_se().is_online_mp())


## What the host says goes to the others, too, if there are any. False if nobody else heard it.
func tell(text: String) -> bool:
	return works and not is_alone() and why() == "" and normal.say(text)


# --- The lobby ---------------------------------------------------------------------------------

## The host wants the mode in the match of this lobby, or no longer. Only then the others are asked about it.
func want(on: bool) -> void:
	if on == _wanted or normal.lobby() == 0 or not normal.about_lobby().open:
		return
	_look_at_lobby()
	_wanted = on
	_ask()
	_look_around()


## For the page on which a skirmish alone is started, `place` "menu": see `look` in solo.gd.
## For the switch in the lobby, `place` "lobby": `state` is "off", "asking", "yes", "no", "alone", or why it can't be: "nobody_asks", "elsewhere", "unfit".
func look() -> Dictionary:
	var page: Dictionary = solo.look(works)
	if not page.is_empty():
		return page.merged({"place": "menu"})
	var about: Dictionary = normal.about_lobby() if works else {}
	if about.is_empty() or not about.open:
		return {"place": "battle" if is_here() else "", "wanted": _wanted, "state": "", "yes": 0, "all": 0}
	var state := "off"
	if not about.leads and not about.here:
		return {"place": "", "wanted": false, "state": "", "yes": 0, "all": 0}
	if not about.fits:
		state = "unfit"
	elif not about.here:
		state = "elsewhere"
	elif _said.is_empty():
		state = "nobody_asks" if _silent >= GRACE else "off"
	elif _wanted:
		state = {"yes": "yes", "no": "no"}.get(_said.get("state", ""), "asking")
		if state == "asking" and _said.get("all", 0) == 1:
			state = "alone"
	return {"place": "lobby", "wanted": _wanted, "state": state, "yes": _said.get("yes", 0), "all": _said.get("all", 0)}


func _process(seconds: float) -> void:
	_next_look -= seconds
	if _next_look > 0.0:
		return
	_next_look = LOOK_EVERY
	_look_around()
	# Asked also while the host doesn't want it, to find out whether anybody is there who asks the others.
	if works and _lobby != 0 and _said.is_empty() and normal.about_lobby().open:
		_silent += LOOK_EVERY
		_next_ask -= LOOK_EVERY
		if _next_ask <= 0.0:
			_next_ask = ASK_EVERY
			_ask()


func _look_around() -> void:
	if works:
		_look_at_lobby()
		var about: Dictionary = normal.about_lobby()
		if about.is_empty() or about.playing or not about.here:
			normal.one_window(false)
		elif about.open:
			normal.one_window(_wanted and about.fits and _said.get("state") == "yes")
	var shown := look()
	if shown != _shown:
		_shown = shown
		changed.emit()


# A wish counts for one lobby, and so does what was said there.
func _look_at_lobby() -> void:
	var now: int = normal.lobby()
	if now == _lobby:
		return
	_lobby = now
	_wanted = false
	_said = {}
	_silent = 0.0
	_next_ask = 0.0


func _ask() -> void:
	if _api != null:
		_api.emit(ASK, {"mod": MOD, "part": PART, "on": _wanted})


## Everything as the game had it.
func let_go() -> void:
	if _wanted:
		_wanted = false
		_ask()
	if normal != null and works:
		normal.let_go()
	set_process(false)

