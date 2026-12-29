extends RefCounted
## The story of a match over the way between windows and battle (docs/networked-story.md), in the place of the lobby's notes. A part of
## joining.gd, only there while `STORY` in way_switch.gd is on. The notes still say who is in the battle, what time it is there, and
## what concerns Gods Eye View. The host's own window hears the story directly, as before.
## Puts story_battle.gd and story_window.gd in their places. Knows neither the game nor Steam.

signal show(message: Dictionary)     # on a guest: for the screens
signal said_before(lines: Array)     # on a guest: what was said while this window wasn't there
signal to_engine(message: Dictionary)
signal refused(why: String)          # an answer or a call of this player didn't count

var story                            # online/story.gd
var time: Callable                   # () -> battle time
var battle                           # story_battle.gd
var window                           # story_window.gd

var _tells := false
var _hears := false


func setup(load_part: Callable, rules: GDScript) -> bool:
	var of := ["online/story_battle.gd", "online/story_window.gd"].map(func(path: String): return load_part.call(path))
	if not of.all(func(x) -> bool: return x is GDScript):
		return false
	battle = of[0].new()
	window = of[1].new()
	battle.rules = rules
	window.rules = rules
	battle.to_engine.connect(to_engine.emit)
	window.show.connect(show.emit)
	window.said_before.connect(said_before.emit)
	window.refused.connect(refused.emit)
	return true


# --- From joining.gd ----------------------------------------------------------------------------------------------

func battle_begins(way, scenario: Dictionary) -> void:
	if not story.tells():                # nobody else is in this battle
		return
	_tells = true
	battle.way = way
	battle.picture = story.picture
	battle.dress = story.dress
	battle.begin(scenario)
	battle.expected = story.expected
	story.expected = []                  # one of the two says who is missing, not both
	story.by_way = true


func battle_ends() -> void:
	_tells = false
	battle.end()
	battle.way = null


func window_begins(way, scenario: Dictionary) -> void:
	if _tells or story.host == 0:
		return
	_hears = true
	window.way = way
	window.begin(scenario)


func window_ends(_why: String) -> void:
	_hears = false
	window.end()
	window.way = null


func tick(seconds: float) -> void:
	if _tells:
		battle.tick(seconds, time.call())
	elif _hears:
		window.tick(seconds)


# --- From online.gd -----------------------------------------------------------------------------------------------

## What the engine says.
func pass_on(message: Dictionary) -> void:
	if _tells:
		battle.pass_on(message)


## Whether this window gets its story here.
func hears() -> bool:
	return _hears
