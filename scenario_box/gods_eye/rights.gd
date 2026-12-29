extends RefCounted
## Whether Gods Eye View may be used at this moment, and for what. Asked before every action, so it answers from what is so
## now and never from an old yes.
## Three things decide: what the maker of the scenario allows (`gods_eye` in the scenario), whether anybody else is in the
## battle, and if so, whether all of them have agreed (agreement.gd).

const PARTS := ["units", "control", "triggers", "effects", "messages"]     # as in words.json, "gods_eye"

static var limits: GDScript           # gods_eye/limits.gd. Without it nobody has a mode with limits, never one without them

var scenario_now := Callable()       # () -> the scenario that is being played, or {}
var alone := func() -> bool: return true     # nobody else is in this battle
var one_window := false              # the battle runs in a program of its own, and whoever asks sits at its only window (docs/second-program.md)
var online                           # online/online.gd, or null
var _mode                            # gods_eye/mode.gd. Its `skirmish` answers for a normal skirmish


func setup(mode) -> void:
	_mode = mode
	scenario_now = mode.battle.scenario
	alone = func() -> bool: return mode.alone.call()
	if limits == null and mode.get("load_part") is Callable and mode.load_part.is_valid():
		limits = mode.load_part.call("gods_eye/limits.gd")


## What a scenario lets the host do. Left out: everything, because then a maker needs to know nothing of it.
static func allowed(scenario: Dictionary) -> Array:
	var said = scenario.get("gods_eye", "yes")
	if said is Array:
		return PARTS.filter(func(p): return p in said)
	if said is Dictionary:
		return PARTS.filter(func(p): return p in limits.parts(said)) if limits != null else []
	return PARTS.duplicate() if said is String and said == "yes" else []


## What a role has by itself (`gods_eye` in `seats`), whatever the scenario lets the host do. Mostly nothing.
static func of_role(scenario: Dictionary, seat: String) -> Array:
	var role = scenario.get("seats", {}).get(seat, {})
	return allowed(role) if role is Dictionary and role.has("gods_eye") else []


## The limits that count in this seat, as a lobby tells them, or {} for none. "print" is another one as soon as anything about
## them is. {"print", "have": [{"name", "start", "most", "each"}], "do": [{"do", "part", "name", "most": -1 for any number, "places": only in some}]}
static func told(scenario: Dictionary, seat: String) -> Dictionary:
	var l: Dictionary = limits.of(scenario, seat) if limits != null else {}
	if l.is_empty():
		return {}
	var out := {"print": "", "have": [], "do": []}
	var numbers := {}
	for n in l.get("resources", {}):
		numbers[n] = scenario.get("values", {}).get(n, {})
		out.have.append({"name": l.resources[n].get("name", ""), "start": int(numbers[n].get("start", 0)), "most": int(numbers[n].get("most", 0)), "each": float(l.resources[n].get("each_minute", 0))})
	for n in l.get("can", {}):
		var e: Dictionary = l.can[n]
		out.do.append({"do": str(e.get("do", "")), "part": limits.DO.get(str(e.get("do", "")), {}).get("part", ""), "name": e.get("name", ""), "most": int(e.get("most", -1)), "places": e.has("places")})
	out.print = JSON.stringify([l, numbers], "", true, true).sha256_text().left(12)
	return out


## `who`: the person who would like to do something, by the number that the battle gave them (online/way_battle.gd),
## the same when they come back. 0 is whoever sits here.
## The battle asks it for each request, at the moment in which it is carried out. In a window without the battle it only says
## what to show.
## {"on", "why": for the player if it is off, "may": parts, "alone", "can_ask": the others could be asked now, "commander": an
## AI program may lead units, too, "can_ask_commander": the others could be asked about that, "seat": whose limits count (`of` and
## `pool` in limits.gd). Mostly their own, but a host who stands in for somebody has that one's}
func now(who := 0) -> Dictionary:
	if one_window:
		who = 0
	var out := {"on": false, "why": "", "may": [], "alone": true, "can_ask": false, "commander": false, "can_ask_commander": false, "seat": ""}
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
		out.seat = there.get("seat", "")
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
	else:
		out.seat = _own_seat()
		if scenario.get("seats", {}).get(out.seat, {}).get("gods_eye") is Dictionary:
			may = of_role(scenario, out.seat)
	# Whoever counts what is used up says so. Until then the mode stays shut where a maker set limits.
	if out.why == "" and _has_limits(scenario, out.seat) and not _are_counted():
		out.why = "The maker of this scenario limits Gods Eye View, and this version of The Scenario Box can't keep to that yet."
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


func _own_seat() -> String:
	var battle = _mode.get("battle") if _mode != null else null
	return str(battle.own_seat()) if battle != null and battle.has_method("own_seat") else ""


# Whether something counts what is used up: counting.gd, which belongs to battle_desk.gd.
func _are_counted() -> bool:
	var desk = _mode.get("desk") if _mode != null else null
	return desk != null and desk.get("counting") != null


# Also if limits.gd isn't there.
static func _has_limits(scenario: Dictionary, seat: String) -> bool:
	var role: Dictionary = scenario.get("seats", {}).get(seat, {})
	return (role.gods_eye if role.has("gods_eye") else scenario.get("gods_eye")) is Dictionary
