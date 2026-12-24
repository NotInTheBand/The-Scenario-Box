extends RefCounted
## Whether Gods Eye View may be used at this moment, and for what. Asked before every action, so it answers from what is so
## now and never from an old yes.
## Three things decide: what the maker of the scenario allows (`gods_eye` in the scenario), whether anybody else is in the
## battle, and if so, whether all of them have agreed (agreement.gd).

const PARTS := ["units", "control", "triggers", "effects", "messages"]     # as in words.json, "gods_eye"

var scenario_now := Callable()       # () -> the scenario that is being played, or {}
var alone := func() -> bool: return true     # nobody else is in this battle
var online                           # online/online.gd, or null
var _mode                            # gods_eye/mode.gd. Its `skirmish` answers for a normal skirmish


func setup(mode) -> void:
	_mode = mode
	scenario_now = mode.battle.scenario
	alone = func() -> bool: return mode.alone.call()


## What a scenario lets the host do. Left out: everything, because then a maker needs to know nothing of it.
static func allowed(scenario: Dictionary) -> Array:
	var said = scenario.get("gods_eye", "yes")
	if said is Array:
		return PARTS.filter(func(p): return p in said)
	return PARTS.duplicate() if said is String and said == "yes" else []


## {"on", "why": for the player if it is off, "may": parts, "alone", "can_ask": the others could be asked now}
func now() -> Dictionary:
	var out := {"on": false, "why": "", "may": [], "alone": true, "can_ask": false}
	var skirmish = _mode.get("skirmish") if _mode != null else null
	if skirmish != null and skirmish.is_here():
		out.why = skirmish.why()
		out.on = out.why == ""
		out.may = PARTS.duplicate() if out.on else []
		out.alone = alone.call()
		return out
	var scenario: Dictionary = scenario_now.call() if scenario_now.is_valid() else {}
	if scenario.is_empty():
		out.why = "Gods Eye View works in a running scenario."
		return out
	var may := allowed(scenario)
	if online != null and online.is_playing():
		out.alone = false
		var there: Dictionary = online.eye_rights()
		out.why = there.why
		out.can_ask = there.can_ask and not may.is_empty()
		may = may.filter(func(p): return p in there.may)
	elif not alone.call():
		out.alone = false
		out.why = "Gods Eye View needs a yes from everybody in this match, and without the lobby nobody can give or take it back."
	if out.why == "" and may.is_empty():
		out.why = "The maker of this scenario doesn't want Gods Eye View in it."
	elif out.why == "":
		out.on = true
		out.may = may
	return out
