extends RefCounted
## The only file that knows Defilade - Radio, the mod that plays everything one hears of the Box. It finds it by DefiladeSE's events,
## through the same calls as any other mod, and says whether it is there, off, too old or gone.
##
## Radio can come and go at any time, also in the middle of a battle. Nothing in a story waits for a sound, so without it a mission
## goes on without one.

signal came                          # Radio is there, for the first time or again. `now` gives another object than before
signal went                          # it is gone. `now` gives null
signal unheard                       # somebody pressed "listen", and nobody plays it. See `miss`

const ID := "defilade_radio"
const TITLE := "Defilade - Radio"
const PAGE := ""                     # its address on Nexus Mods without "https://www.", once it is out. Until then nobody is offered one
const CONNECT := "defilade_radio_connect"
const HERE := "defilade_radio_here"
const SPEAKS := 1                    # the number of its interface that we were written for
const NEEDS := ["sounds", "voices", "noises", "places", "chimes", "music"]

var api
var _radio: RefCounted
var _why := ""                       # why it didn't answer with itself, in its own word
var _version := ""                   # of Radio, once it answered
var _room: Variant = false           # see `keep_room`


func setup(the_api) -> void:
	api = the_api
	api.on(HERE, func(_what: Variant = null) -> void: look())
	look()


## What plays our sounds, or null. Ask each time, never keep it: the one before is closed when Radio comes back.
func now() -> RefCounted:
	return _radio if _radio != null and _radio.is_open() else null      # it says `closed` a moment after it has ended everything


## Asks for Radio unless it is there. Costs next to nothing, so whoever shows whether it is there asks first.
func look() -> void:
	if _radio != null and _radio.is_open():
		return
	_gone()
	var ask := {"api": api, "version": SPEAKS, "needs": NEEDS.duplicate()}
	api.emit(CONNECT, ask)               # heard at once, so the answer is in it now
	_why = str(ask.get("why", ""))
	_version = str(ask.get("radio_version", "")).left(24)
	var got: Variant = ask.get("radio")
	if got is RefCounted and got.has_method("is_open") and got.has_signal("closed") and got.is_open():
		_radio = got
		_radio.closed.connect(_gone)
		_tell_room()
		came.emit()


## "" when it is there. Else "missing", "off", "old", "broken" (there, but it didn't start) or "no_screen" (nobody would hear it).
func trouble() -> String:
	look()
	if _radio != null:
		return ""
	if _why == "radio_too_old":
		return "old"
	if _why == "no_screen":
		return "no_screen"
	var se = api.get_se()
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	var one: Variant = mods.get(ID) if mods is Dictionary else null
	if not one is Dictionary:
		return "missing"
	return "off" if one.get("status") == "disabled" else "broken"


## Whoever should play something that the player asked for with a click, and has no Radio, says so here. Not for a battle, which goes on in silence.
func miss() -> void:
	unheard.emit()


## Which version of Radio there is, "" if nobody knows.
func version() -> String:
	if _version != "":
		return _version
	var se = api.get_se()
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	var one: Variant = mods.get(ID) if mods is Dictionary else null
	var says: Variant = one.get("manifest") if one is Dictionary else null
	return str(says.get("version", "")).left(24) if says is Dictionary else ""


## Where the radio on the screen would be in our way: `true` while something of ours fills the screen, a list of Rect2 for places that players
## have to see, `false` for nothing. Say it as often as you like, Radio only hears what is new. One that comes later hears it, too.
func keep_room(what: Variant) -> void:
	if typeof(what) == typeof(_room) and what == _room:
		return
	_room = what
	_tell_room()


func _tell_room() -> void:
	var there := now()
	if there != null and there.has_method("make_room"):
		there.make_room(_room)


## When the Box is switched off: Radio ends at once what we began.
func let_go() -> void:
	if _radio != null and _radio.is_open():
		_radio.close()
	_gone()


func _gone() -> void:
	if _radio == null:
		return
	if _radio.closed.is_connected(_gone):
		_radio.closed.disconnect(_gone)
	_radio = null
	went.emit()
