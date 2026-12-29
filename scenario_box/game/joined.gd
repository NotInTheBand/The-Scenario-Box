extends Node
## A battle on somebody else's computer, seen from here: into the host's match by the game's own way, and out again.
## Or a battle of this player's own in a second program on this computer (second.gd): `take` in place of `go`.
## The game brings the map, the units and what they do. Of ours there are only a drawn map, which has to be the same on
## both sides, the houses that the scenario adds or takes away, the fog of war, the copy of the saved war, and what the screens show, which comes from the host (online/story.gd).

signal told(message: Dictionary)     # as from battle.gd: loading, in, left, problem
signal log_line(text: String)

const MOST := 1000                   # people with a sign. The host is another computer, so there is an end to it
const NEEDS := {"units/veterancy.gd": ["book"]}    # for the names above people. Without it there are none
const FOG_NEEDS := {"ui/fog_of_war.gd": ["setup", "reveal_all", "show_markers"], "ui/fog_shroud.gd": ["setup", "reveal_all"]}

enum Is { IDLE, GOING, IN }
const LINKS := 12.0                  # seconds in which the way to the host has to be there
const PATIENCE := 240.0              # seconds until going in counts as failed. The other computers build the map, too

var field
var war
var maps
var land                              # land.gd: every computer changes the houses for itself, the game sends the rest
var lobby                            # lobby.gd
var second                           # second.gd while the battle is in a second program, otherwise null
var is_ := Is.IDLE

var has_dismount := false             # the scenario lets players have the window of our mod Dismount (dismount.gd)

var _wait := 0.0
var _linked := false                  # there was a connection to the host, so without one it has ended
var _map := {}                        # what has to be built here, too (for_guest in land.gd)
var _builds := false                  # and is being built now
var _run := 0
var _soldiers := {}                   # person -> the number the game gave this man on every computer
var _finds := false
var _fog := false                     # the scenario has fog of war. Each computer draws its own, for the side of its player


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## `scenario` as from reader.for_play. `say`: "@text" to words.
func go(scenario: Dictionary, say: Callable) -> void:
	if is_ != Is.IDLE:
		return
	if not field.menu_is_up():
		return _no("A match can only be joined from the main menu.")
	if not war.remember():
		return _no("Your saved war couldn't be copied first, so nothing was started.")
	_fog = _has_fog(scenario)
	if _fog and not field.missing(FOG_NEEDS, {}, []).is_empty():
		# Without it this player would see everything, and the others wouldn't.
		return _no("This scenario needs fog of war, and this version of Defilade has changed, so The Scenario Box can't draw it. An update of the mod is needed.")
	var why: String = maps.begin(scenario, say)
	if why != "":
		return _no(why)
	is_ = Is.GOING
	has_dismount = is_same(scenario.get("dismount"), true)
	field.note_menu()
	_begin(scenario)
	_wait = PATIENCE
	_linked = false
	field.own_ending(true)
	told.emit({"m": "loading", "part": "join", "share": 0.1})
	lobby.go_in()


## The battle of this player's own scenario, which runs in a second program. The map stands here already, and the saved war was copied.
func take(scenario: Dictionary, second_) -> void:
	if is_ != Is.IDLE:
		return
	second = second_
	_fog = _has_fog(scenario) and field.missing(FOG_NEEDS, {}, []).is_empty()
	_begin(scenario)
	is_ = Is.GOING
	if second.is_in():
		_get_in(true)
	else:
		_not_in("The battle's own program couldn't be reached. You can try it again.")


## The battle over there begins anew on the same ground (second_window.gd). What the map got from us stays, as it does over there.
func begin_anew() -> void:
	_soldiers = {}
	if is_ == Is.IN:
		field.forget_last(_fog)


func _has_fog(scenario: Dictionary) -> bool:
	return scenario.get("needs") is Array and "fog" in scenario.needs


func _begin(scenario: Dictionary) -> void:
	_run += 1
	_builds = false
	_map = land.for_guest(scenario.map) if scenario.get("map") is Dictionary else {}
	_soldiers = {}
	_finds = field.missing(NEEDS, {}, []).is_empty()
	if not _finds:
		log_line.emit("Names above people of the story can't be shown here. This version of the game lacks what they need.")


func leave() -> void:
	if is_ != Is.IDLE:
		if _fog and is_ == Is.IN:
			field.fog_off()
		field.leave()
		_over("")


## In the match, and with everything of the map in its place. What falls from now on the game tells by itself.
func is_ready() -> bool:
	return is_ == Is.IN and not _builds


## What the host tells the screens. Signs say which soldier a person is. True if it isn't for a screen.
func hear(message: Dictionary) -> bool:
	if message.get("m") == "ruins":
		var json := JSON.new()              # says nothing about nonsense
		if is_ready() and json.parse(str(message.get("fell"))) == OK and json.data is Dictionary:
			land.let_fall(json.data)
		return true
	if message.get("m") == "sign" and message.get("on") == true and message.has("who") and message.has("soldier") and _soldiers.size() < MOST:
		_soldiers[message.who] = int(message.soldier)
	return false


## As in battle.gd, for people with a sign. Other things aren't known here: null.
func where(what: String, n: String):
	if is_ != Is.IN or not _finds or what != "person" or not _soldiers.has(n):
		return null
	var book = field.script("units/veterancy.gd").book(field.game())
	var man = book.bodies.get(_soldiers[n]) if book != null and "bodies" in book else null
	if not is_instance_valid(man) or not man.is_inside_tree():
		return null
	var at: Vector3 = man.global_position
	return [at.x, at.y, at.z]


func _process(seconds: float) -> void:
	if is_ == Is.GOING:
		_wait -= seconds
		var linked: bool = lobby.is_linked()
		_linked = _linked or linked
		if lobby.is_in():
			# On other land than the host's, the game itself says so and doesn't let anybody in.
			_get_in(maps.end())
		# A map that is being built is never left in the middle, as long as the way to the host holds.
		elif _wait <= 0.0 or lobby.ours == 0 and field.menu_is_up() or not linked and (_linked or _wait < PATIENCE - LINKS):
			_not_in("The match of the host couldn't be joined. You can try it again.")
	elif is_ == Is.IN and field.menu_is_up():
		_over(_why_ended())
	elif is_ == Is.IDLE:
		field.menu_as_before()


func _get_in(built: bool) -> void:
	is_ = Is.IN
	field.hide_tools()
	if _fog:
		field.fog_on()
	if not built:
		log_line.emit("The drawn land of this map wasn't built here.")
	_builds = land.has_work(_map)
	told.emit({"m": "in"})
	if _builds:
		_build()


func _not_in(text: String) -> void:
	var why := _why_ended()
	_give_back()
	if not field.menu_is_up():
		field.leave()
	told.emit(_with_war({"m": "problem", "text": text, "why": why}))


func _why_ended() -> String:
	return lobby.why_ended() if second == null else second.last_words()


# The game has compared the maps by now, as they were before anybody changed them.
func _build() -> void:
	var run := _run
	if land.missing().is_empty():
		field.is_guest()
		var came: Array = await land.lay(_map, {})
		if run != _run or is_ != Is.IN:
			return
		for x in came:
			if x.why != "":
				log_line.emit("map.%s: %s" % [x.id, x.why])
	else:
		log_line.emit("The houses that this scenario changes can't be changed here. This version of the game lacks what that needs.")
	_builds = false


# `why`: in the words of the game or the host, or "" if the player left.
func _over(why: String) -> void:
	_give_back()
	told.emit(_with_war({"m": "left", "then": "together", "why": why}))


# On every way out, also when nobody got in: has the player's saved war stayed as it was?
func _with_war(message: Dictionary) -> Dictionary:
	if war.can_put_back():
		message["warning"] = "Your saved war isn't what it was before this scenario. A copy is in %s." % ProjectSettings.globalize_path(war.copies)
		log_line.emit(message.warning)
	return message


func _give_back() -> void:
	is_ = Is.IDLE
	second = null
	_soldiers = {}
	_map = {}
	_builds = false
	_run += 1
	land.give_back()
	maps.end()
	field.give_back()


func _no(why: String) -> void:
	told.emit({"m": "problem", "text": why})
