extends RefCounted
## Whether Gods Eye View may be used at this moment, and for what. Asked before every action, so it answers from what is so
## now and never from an old yes.
## Three things decide: what the maker of the scenario allows (`gods_eye` in the scenario), whether anybody else is in the
## battle, and if so, whether all of them have agreed (agreement.gd).

const PARTS := ["units", "control", "triggers", "effects", "messages"]     # as in words.json, "gods_eye"
## With limits: the part that each `do` needs. The same as DO in limits.gd, which this file can't load. A test compares.
const FOR_HELP := {"bring": "units", "move": "units", "heal": "units", "refill": "units", "remove": "units", "order": "control",
	"smoke": "effects", "explode": "effects", "fire": "effects", "lay_mines": "effects", "say": "messages"}

var scenario_now := Callable()       # () -> the scenario that is being played, or {}
var alone := func() -> bool: return true     # nobody else is in this battle
var one_window := false              # the battle runs in a program of its own, and whoever asks sits at its only window (docs/second-program.md)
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
	if said is Dictionary:                 # with limits: what its entries need. What they allow is for limits.gd
		var can = said.get("can")
		var needs: Array = can.values().map(func(e): return FOR_HELP.get(str(e.get("do")), "") if e is Dictionary else "") if can is Dictionary else []
		return PARTS.filter(func(p): return p in needs)
	return PARTS.duplicate() if said is String and said == "yes" else []


## What a role has by itself (`gods_eye` in `seats`), whatever the scenario lets the host do. Mostly nothing.
static func of_role(scenario: Dictionary, seat: String) -> Array:
	var role = scenario.get("seats", {}).get(seat, {})
	return allowed(role) if role is Dictionary and role.has("gods_eye") else []


## `who`: the person who would like to do something, by the number that the battle gave them (online/way_battle.gd),
## the same when they come back. 0 is whoever sits here.
## The battle asks it for each request, at the moment in which it is carried out. In a window without the battle it only says
## what to show.
## {"on", "why": for the player if it is off, "may": parts, "alone", "can_ask": the others could be asked now, "commander": an
## AI program may lead units, too, "can_ask_commander": the others could be asked about that}
func now(who := 0) -> Dictionary:
	if one_window:
		who = 0
	var out := {"on": false, "why": "", "may": [], "alone": true, "can_ask": false, "commander": false, "can_ask_commander": false}
	var skirmish = _mode.get("skirmish") if _mode != null else null
	if skirmish != null and skirmish.is_here():
		out.why = skirmish.why() if who == 0 else "In a skirmish only the host can use Gods Eye View."
		out.on = out.why == ""
		out.may = PARTS.duplicate() if out.on else []
		out.alone = alone.call()
		out.commander = out.on and out.alone          # nobody asks the others about it there yet
		return out
	var scenario: Dictionary = scenario_now.call() if scenario_now.is_valid() else {}
	if scenario.is_empty():
		out.why = "Gods Eye View works in a running scenario."
		return out
	var may := allowed(scenario)
	if who == 0 and alone.call() and _mode != null and _mode.battle.has_method("own_seat"):
		var mine := of_role(scenario, _mode.battle.own_seat())          # with others the lobby answers this, below
		may = may if mine.is_empty() else mine
	var agreed := true
	var can_ask := false
	if online != null and online.is_playing():
		out.alone = false
		var there: Dictionary = online.eye_rights(who)
		out.why = there.why
		out.can_ask = there.can_ask and not (may.is_empty() and there.get("of_role", []).is_empty())
		agreed = "commander" in there.may
		can_ask = not agreed and there.get("can_ask_more", false) and "units" in may and "control" in may
		var maker: Array = there.get("of_role", [])             # a role made for it can have more than the scenario lets the host do
		may = (may if maker.is_empty() else maker).filter(func(p): return p in there.may)
	elif who != 0:
		out.why = "Nobody else is in this battle."
	elif not alone.call():
		out.alone = false
		out.why = "Gods Eye View needs a yes from everybody in this match, and without the lobby nobody can give or take it back."
	if out.why == "" and may.is_empty():
		out.why = "The maker of this scenario doesn't want Gods Eye View in it."
	elif out.why == "":
		out.on = true
		out.may = may
		out.commander = agreed and "units" in may and "control" in may
		out.can_ask_commander = can_ask
	return out


## Asks everybody in the battle whether an AI may command, too. "" or why not. Meanwhile, and after a no, everything else goes on.
func ask_commander() -> String:
	return online.ask_eye(["units", "control", "commander"]) if online != null else ""
