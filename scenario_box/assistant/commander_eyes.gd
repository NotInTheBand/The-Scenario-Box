extends RefCounted
## What an AI commander sees of the running battle, in words. As the commander of a side it's only what that side knows: its own
## units, and the enemies its men have noticed. As the game master it's everything.
##
## No names of players and nothing they wrote ever stands in here. Texts of the scenario come from a stranger, so they are
## shortened and stand in quotes.

const FORGET := 240.0            # seconds of battle for which an enemy whom nobody sees any more is still told
const FAR := 60.0                # metres an enemy has to move before it's told again
const HURT := 0.25               # the part of a group that has to fall before it is news at once
const THERE := 25.0              # metres from the aim that count as having got there
const MOST_LINES := 90
const CLOSE := 100.0             # metres to a noticed enemy that are told at once
const NEARBY := 250.0            # metres up to which the nearest noticed enemy stands in a group's line
const STUCK := 120.0             # seconds on the way without getting nearer, after which that is told
const HELD_UP := 45.0            # and with an enemy near, because then they won't go on by themselves
const OLD := 120.0               # seconds after which an enemy nobody has seen again is only counted
const CALM := 25.0               # seconds without a shot at its side after which it's quiet
const LATELY := 300.0            # seconds for which losses are counted together
const BY_HOUSES := 10.0          # metres from a house that count as being among houses

var c                            # commander.gd
var mode
var spotted := {}                # enemy group -> {"men", "vehicles", "at", "seen", "time", "side"}, as our side knows it

var _ground: RefCounted          # edit/ground.gd, for the land
var _looked_at_land := false
var _told := {}                  # what the AI has heard of last: {"groups", "enemies", "goals"}
var _doing := {}                 # group -> {"text", "at"}: what the AI told it to do, until it is done
var _done := []                  # lines about that, not told yet
var _came := []                  # groups it brought that are there now and have no order yet
var _known_land := false         # it has heard which units and places there are
var _names := {}                 # enemy group -> what the AI calls it, as its own name may tell more than the men know
var _joined := {}                # groups that became part of another
var _whole := {}                 # group -> men with whom it began anew after joining
var _men := {}                   # group -> men at the last look, to count who falls
var _losses := []                # [time, how many]
var _lost_all := 0
var _last := []                  # [time, our men, the others'] at the last look. After the battle nobody can tell any more
var _began := 0.0
var _last_shot := -1.0e9
var _since := 0.0                # since when it has been as loud or quiet as it is now
var _loud := false


func setup(commander, mode_) -> void:
	c = commander
	mode = mode_


func begin() -> void:
	spotted = {}
	_told = {}
	_doing = {}
	_done = []
	_came = []
	_known_land = false
	_men = {}
	_names = {}
	_joined = {}
	_whole = {}
	_losses = []
	_lost_all = 0
	_last = []
	_began = mode.battle.time()
	_since = _began
	_last_shot = -1.0e9
	_loud = false
	_ground = null
	_looked_at_land = false
	_remember()


# --- Looking -----------------------------------------------------------------------------------

## Once a second. What the men know is worked out by watch.gd anyway; this only asks for it.
func sample() -> void:
	var now: float = mode.battle.time()
	for n in _doing.keys():
		if not mode.control.has_order(n) and not c.rides_in(n):
			_note_done(n)
		else:
			_note_stuck(n, now)
	_feel(now)
	_last = [now, _all_men(true), _all_men(false)]
	if c.is_master():
		return
	var noticing = mode.battle.noticing
	if noticing == null or not noticing.works:
		return
	for n in ours():
		noticing.look_for(n)
	for side in c.sides:
		var known: Dictionary = noticing.known_by(side)
		for n in known:
			if n == "" or not _is_ours_side(_side_of(n)):
				spotted[n] = known[n].merged({"time": now})
	for n in spotted.keys():
		if now - spotted[n].time > FORGET:
			spotted.erase(n)
		elif n != "" and now - spotted[n].time > 10.0:
			spotted[n].seen = false


# How loud it is, and who fell. What is told of that is how the battle goes, not each shot.
func _feel(now: float) -> void:
	var fell := 0
	var on := {}
	for n in ours():
		var men := int(group(n).get("men", 0))
		if is_taxi(n) or _joined.has(n):
			continue
		on[n] = men
		fell += maxi(0, int(_men.get(n, men)) - men)
		if mode.battle.noticing != null and mode.battle.noticing.is_shot_at(n):
			_last_shot = now
	for n in _men:
		if not on.has(n):
			fell += _men[n]
	_men = on
	if fell > 0:
		_losses.append([now, fell])
		_lost_all += fell
	_losses = _losses.filter(func(x): return now - x[0] < LATELY)
	var loud := now - _last_shot < CALM
	if loud != _loud:
		_loud = loud
		_since = now if loud else _last_shot


# "Under fire for 3:10, 7 men lost in the last 5 minutes."
func _mood() -> String:
	var fell: int = _losses.reduce(func(sum, x): return sum + x[1], 0)
	var lately: int = _losses.reduce(func(sum, x): return sum + (x[1] if mode.battle.time() - x[0] < 60.0 else 0), 0)
	return "%s for %s%s." % ["Under fire" if _loud else "Quiet", _long(mode.battle.time() - _since), ", %d men lost in the last minute and %d in the last five" % [lately, fell] if fell > 0 else ""]


static func _long(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func stamp(t: float) -> String:
	return _long(t)


## How strong the sides are beside each other, very roughly, whatever has been noticed. A commander who is to give a good battle has
## to know when to ease off. Only alone: with others it's told no more than they have agreed to.
func balance() -> String:
	if c.is_master() or not mode.alone.call():
		return ""
	var part: float = _all_men(true) / maxf(1.0, _all_men(false))
	for step in [[0.5, "less than half as strong as"], [0.8, "weaker than"], [1.25, "about as strong as"], [2.0, "stronger than"]]:
		if part < step[0]:
			return "Your side is %s the other." % step[1]
	return "Your side is more than twice as strong as the other."


func _all_men(ours_: bool) -> int:
	var sum := 0
	for n in groups():
		if (_side_of(n) in c.sides) == ours_ and not is_taxi(n):
			sum += int(group(n).get("men", 0))
	return sum


## The last word: how it went.
func tally() -> String:
	if c.is_master() or _last.is_empty():
		return ""
	return "You commanded for %s, lost %d men and have %d left%s." % [_long(_last[0] - _began), _lost_all, _last[1], ", and the other side has %d" % _last[2] if mode.alone.call() else ""]


## The vehicles that only bring somebody in and drive away. They are nobody's to lead, and their going is no loss.
func is_taxi(n: String) -> bool:
	return mode.units != null and mode.units.has_method("is_taxi") and mode.units.is_taxi(n)


## This one became part of another. That is no loss.
func forget_group(n: String) -> void:
	_told.get("groups", {}).erase(n)
	_men.erase(n)
	_doing.erase(n)
	_joined[n] = true


## This one has taken in others. From now on it counts as whole.
func whole_again(n: String) -> void:
	_whole[n] = int(group(n).get("men", 0))
	_men[n] = _whole[n]


## Somebody it brought in is out of the trucks. `free`: without an order for now.
func came(n: String, free: bool) -> void:
	var g := group(n)
	_done.append("%s is there, %d men at %s%s." % [n, g.men, spot(g.at), ", and waits for your order" if free else ", and goes on as you said"])
	if free:
		_came.append(n)
	_told.get("groups", {})[n] = _state_of(n, g)


func _note_done(n: String) -> void:
	var had: Dictionary = _doing[n]
	_doing.erase(n)
	var g := group(n)
	if g.is_empty() or g.men + g.vehicles == 0 or c.theirs.has(n):
		return                       # told as lost or as somebody else's anyway
	var holds := ", and holds there" if g.owner == "story" else ", and the game's AI leads it on" if g.owner == "ai" else ""
	var left := Vector2(g.at[0], g.at[1]).distance_to(Vector2(had.at[0], had.at[1])) if not had.at.is_empty() and g.at != null else 0.0
	if left > THERE:
		_done.append("%s has stopped %d m short of \"%s\", at %s%s." % [n, roundi(left), had.text, spot(g.at), holds])
	else:
		_done.append("%s has done \"%s\"%s." % [n, had.text, holds])


## The AI has told it something. `at` is where to, or [].
func told_to(n: String, text: String, at: Array) -> void:
	_doing[n] = {"text": text, "at": at, "near": INF, "since": mode.battle.time(), "told": false}
	_came.erase(n)


## So close to where it was sent that others can count on it, also while it still fights there.
func is_at_aim(n: String) -> bool:
	return _doing.has(n) and _left(n) <= THERE


# Metres that are left to where it was sent, or INF.
func _left(n: String) -> float:
	var g := group(n)
	var to: Array = _doing[n].at
	return INF if to.is_empty() or g.get("at") == null else Vector2(g.at[0], g.at[1]).distance_to(Vector2(to[0], to[1]))


# Under fire a squad can lie in a ditch for minutes. Its commander has to hear of it.
func _note_stuck(n: String, now: float) -> void:
	var left := _left(n)
	var had: Dictionary = _doing[n]
	if left == INF or left <= THERE or c.rides_in(n) or left < had.near - 15.0:
		had.near = minf(left, had.near)
		had.since = now
		return
	var foe := _nearest(n)
	var held: bool = not foe.is_empty() and foe[1] <= NEARBY
	if now - had.since < (HELD_UP if held and not had.told else STUCK):
		return
	had.since = now
	had.told = true
	var why := ": it has stopped to fight %s, %d m %s" % [foe[0] if foe[0] != "" else "somebody", roundi(foe[1]), foe[2]] if held else ""
	_done.append("%s gets no further with \"%s\", %d m are left%s." % [n, had.text, roundi(left), why])


## What the AI calls an enemy group. How a scenario names it ("ambush_north") is nothing its men could know.
func alias(n: String) -> String:
	if n == "" or c.is_master() or _is_ours_side(_side_of(n)):
		return n
	if not _names.has(n):
		_names[n] = "enemy_%d" % (_names.size() + 1)
	return _names[n]


## And back.
func real(name_: String) -> String:
	var found = _names.find_key(name_)
	return found if found != null else name_


func groups() -> Dictionary:
	return mode.battle.scenario().get("groups", {})


func _side_of(n: String) -> String:
	return str(groups().get(n, {}).get("side", ""))


func _is_ours_side(side: String) -> bool:
	return c.is_master() or side in c.sides


## The groups on the field that the AI has to do with.
func ours() -> Array:
	return groups().keys().filter(func(n): return _is_ours_side(_side_of(n)) and mode.engine().about_group(n).get("is") == "here" and _is_there(n))


func _is_there(n: String) -> bool:
	var g := group(n)
	return int(g.get("men", 0)) + int(g.get("vehicles", 0)) > 0


func group(n: String) -> Dictionary:
	return mode.battle.about(n)


func men_of(side: String) -> int:
	var sum := 0
	for n in groups():
		if _side_of(n) == side and not is_taxi(n):
			sum += int(group(n).get("men", 0))
	return sum


## Where a side stands: the middle of its men, or [].
func middle_of(side: String) -> Array:
	var sum := Vector2.ZERO
	var many := 0
	for n in groups():
		var g := group(n) if _side_of(n) == side and not is_taxi(n) else {}
		if not g.is_empty() and g.at != null and g.men > 0:
			sum += Vector2(g.at[0], g.at[1]) * g.men
			many += g.men
	return [] if many == 0 else [snappedf(sum.x / many, 0.1), snappedf(sum.y / many, 0.1)]


## Places with a name, and those of the goals that the AI knows of.
func places() -> Dictionary:
	var all: Dictionary = mode.battle.scenario().get("places", {})
	if c.is_master():
		return all
	var out := {}
	for aim in mode.engine().open_aims():
		if aim.side in c.sides and aim.has("place") and all.has(aim.place):
			out[aim.place] = all[aim.place]
	for n in all:
		if all[n].has("name") and not n.begins_with("eye_"):
			out[n] = all[n]
	return out


# --- Everything ----------------------------------------------------------------------------------

## `all`: also what it has heard before and what doesn't change.
func look(all := false) -> String:
	all = all or not _known_land
	_known_land = true
	var out := []
	if c.is_master():
		out.append("You are the game master of this battle. You see everything on every side.")
	else:
		out.append("You command %s in this battle. You know only what your own men know." % " and ".join(c.sides.map(_side_title)))
	out.append("%s %s %s" % [clock(), _mood(), balance()])
	out.append_array(c.wants(all))
	out.append("")
	var s: Dictionary = mode.battle.scenario()
	for side in s.get("sides", {}):
		if not _is_ours_side(side):
			continue
		var mine := ours().filter(func(n): return _side_of(n) == side and not is_taxi(n))
		var ai: Dictionary = mode.control.side(side)
		out.append("%s, %d men in %d groups%s:" % [_side_title(side), men_of(side), mine.size(), ", led by the game's AI (aim: %s) apart from those with your orders" % ai.aim if ai.ai else ""])
		for n in mine:
			out.append("- " + _group_line(n))
		if mine.is_empty():
			out.append("- nobody is on the field")
	out.append("")
	if not c.is_master():
		out.append("ENEMIES YOUR SIDE HAS NOTICED:")
		if spotted.is_empty():
			out.append("- nobody yet")
		var old := 0
		for n in spotted:
			if mode.battle.time() - spotted[n].time > OLD:
				old += 1
			else:
				out.append("- " + _enemy_line(n))
		if old > 0:
			out.append("- and %d that nobody has seen for over %d minutes" % [old, OLD / 60])
	out.append_array(_goals())
	var there := places()
	var lines := there.keys().slice(0, 30).map(_place_line).filter(func(line): return all or line.ends_with(" there)"))
	if not lines.is_empty():
		out.append("PLACES: " + "; ".join(lines))
	if not all:
		_remember()
		return _cut(out)
	out.append("UNITS THERE ARE: " + ", ".join(mode.units.kinds().filter(func(k): return k.off == "").map(func(k): return "%s (%s)" % [k.unit, "vehicle" if k.vehicle else "%d men" % k.men])))
	out.append("In a point [x, z], x grows to the east and z to the south, in metres.")
	_remember()
	return _cut(out)


func clock() -> String:
	var t := int(mode.battle.time())
	return "Battle clock %d:%02d.%s" % [t / 60, t % 60, " Your person has paused the battle." if mode._paused else ""]


func _group_line(n: String) -> String:
	var g := group(n)
	var about: Dictionary = mode.control.about(n)
	var parts := ["%s (%s)" % [n, said(mode.units.called(n))], _strength(g, _whole.get(n, g.men_at_start))]
	if g.at != null:
		var bare: bool = g.men > 0 and g.vehicles == 0 and not c.rides_in(n) and mode.control.knows_cover() and not has_cover(n, g.at)
		parts.append("at " + spot(g.at) + _lies(g.at) + (", NO COVER" if bare else ""))
	var order: Dictionary = about.get("order", {})
	if not order.is_empty():
		parts.append(_order(order) + (", then %d more" % _own_queue(order, about) if _own_queue(order, about) > 0 else ""))
	if c.rides_in(n):
		parts.append("still rides in")
	elif mode.battle.noticing != null and mode.battle.noticing.is_shot_at(n):
		parts.append("UNDER FIRE")
	var foe := _nearest(n)
	if not foe.is_empty() and foe[1] <= NEARBY:
		parts.append("nearest enemy %s, %d m %s" % [foe[0] if foe[0] != "" else "somebody", roundi(foe[1]), foe[2]])
	parts.append(who_leads(n))
	return "; ".join(parts)


# Without the holding that follows each way by itself.
func _own_queue(order: Dictionary, about: Dictionary) -> int:
	var before = order.get("do")
	var many := 0
	for next in about.get("queue", []):
		var what = next.get("do") if next is Dictionary else null
		many += 0 if what == "hold" and before in c.orders.THEN_HOLD else 1
		before = what
	return many


# The noticed enemy that is nearest to this group: [name, metres, direction] or [].
func _nearest(n: String) -> Array:
	var at = group(n).get("at")
	var best := []
	for e in spotted if at != null else {}:
		if mode.battle.time() - spotted[e].time > OLD:
			continue
		var by := Vector2(spotted[e].at[0] - at[0], spotted[e].at[1] - at[1])
		if best.is_empty() or by.length() < best[1]:
			best = [alias(e), by.length(), ground().way(by)]
	return best


## The noticed enemy nearest to a point, as [x, z], or [].
func nearest_foe(at: Array) -> Array:
	var best := []
	var near := INF
	for e in spotted:
		var far := Vector2(spotted[e].at[0], spotted[e].at[1]).distance_to(Vector2(at[0], at[1]))
		if mode.battle.time() - spotted[e].time <= OLD and far < near:
			near = far
			best = spotted[e].at
	return best


## Whether there is something to get behind for this group around a point.
func has_cover(n: String, at) -> bool:
	return mode.control.has_cover(Vector2(at[0], at[1]), int(group(n).get("men", 0)))


# What it stands in, as far as the plan of the land tells.
func _lies(at) -> String:
	var land := ground()
	var p := Vector2(at[0], at[1])
	if land.houses.any(func(h): return h.box.grow(BY_HOUSES).has_point(p)):
		return ", among houses"
	if land._outlines.get("woods", {}).values().any(func(line): return Geometry2D.is_point_in_polygon(p, line)):
		return ", in a wood"
	return ", on high ground" if land.level(p) > 0 or land.height(p) >= 3.0 else ", in the open"


func _strength(g: Dictionary, at_first: int) -> String:
	var out := []
	if g.men_at_start > 0:
		out.append("%d of %d men" % [g.men, maxi(at_first, g.men)])
	if g.vehicles_at_start > 0:
		out.append("%d of %d vehicles" % [g.vehicles, g.vehicles_at_start])
	return " and ".join(out)


func who_leads(n: String) -> String:
	if c.theirs.has(n):
		return "LED BY YOUR PERSON, leave it alone"
	if mode.battle.is_anothers(n):
		return "LED BY ANOTHER PLAYER, leave it alone"
	if c.is_master() and mode.units.rides_for(n) == "player":
		return "ON THE WAY TO A PLAYER, leave it alone"
	if mode.control.has_order(n):
		return "does what you said" if c.led.has(n) else "has an order from above"
	if c.is_master() and c.is_players(n):
		return "LED BY A PLAYER, leave it alone"
	match group(n).get("owner"):
		"ai": return "led by the game's AI"
		"player": return "led by a player"
		"frozen": return "frozen, an order wakes it"
	if c.led.has(n) and not n in _came:
		return "holds there"
	return "waits for an order" if mode.engine().about_group(n).get("order", {}).is_empty() else "does what the mission told it"


static func _order(order: Dictionary) -> String:
	var to = order.get("to")
	return str(order.get("do", "")) + (" [%d, %d]" % [roundi(to[0]), roundi(to[1])] if to is Array else "")


func _enemy_line(n: String) -> String:
	var e: Dictionary = spotted[n]
	var out := []
	if e.men > 0:
		out.append("%d men" % e.men)
	if e.vehicles > 0:
		out.append("%d vehicles" % e.vehicles)
	var ago := int(mode.battle.time() - e.time)
	return "%s: %s at %s, %s" % [alias(n) if n != "" else "somebody", " and ".join(out), spot(e.at), "in sight" if e.seen else "heard or last seen %d s ago" % ago]


func _goals() -> Array:
	var out := []
	var all: Dictionary = mode.story.goals() if mode.story != null and not mode.off.has("story") else {}
	for n in all:
		if all[n].state in ["open", "done", "failed"] and _is_ours_side(all[n].side):
			out.append("- %s (%s): %s" % [n, all[n].state, said(all[n].text)])
	return ["GOALS OF %s:" % ("BOTH SIDES" if c.is_master() else "YOUR SIDE")] + out if not out.is_empty() else []


func _place_line(n: String) -> String:
	var at: Vector3 = mode.battle.place_at(n)
	var name_ := said(places()[n].get("name", ""))
	return n + (" %s" % name_ if name_ != "\"\"" else "") + (" [%d, %d]" % [roundi(at.x), roundi(at.z)] if at.is_finite() else "") + _who_is_in(at, float(places()[n].get("radius", 30.0)))


# Whose men are there, as far as its side knows.
func _who_is_in(at: Vector3, radius: float) -> String:
	if not at.is_finite() or c.is_master():
		return ""
	var near := func(p) -> bool: return p != null and Vector2(p[0], p[1]).distance_to(Vector2(at.x, at.z)) <= radius + 20.0
	var mine: bool = ours().any(func(n): return near.call(group(n).get("at")))
	var foe: bool = spotted.values().any(func(e): return near.call(e.at))
	return " (both sides are there)" if mine and foe else " (your men are there)" if mine else " (enemies are there)" if foe else ""


func _side_title(side) -> String:
	var name_ = mode.battle.scenario().sides.get(side, {}).get("name", "")
	return str(side) + (" (%s)" % said(name_) if name_ is String and name_ != "" else "")


## A text of the scenario: one short line in quotes.
func said(text) -> String:
	return quoted(mode.battle.words(text) if text is String else str(text), 120)


## On one line and in quotes, whatever it holds. Whatever may have a name from the scenario in it goes through here.
static func quoted(text: String, most := 400) -> String:
	return "\"%s\"" % plain(text).left(most).strip_edges()


## Without anything that ends a line or a quote.
static func plain(text: String) -> String:
	var out := ""
	for letter in text:
		var c := letter.unicode_at(0)
		out += " " if c < 32 or c in [0x7f, 0x85, 0x2028, 0x2029] else "'" if c in [0x22, 0x201c, 0x201d, 0x201e, 0x201f, 0xff02] else letter
	return out


# --- What is new -----------------------------------------------------------------------------------

func _now() -> Dictionary:
	var now := {"groups": {}, "enemies": {}, "goals": {}}
	for n in ours():
		var g := group(n)
		if not is_taxi(n) and not c.rides_in(n):
			now.groups[n] = _state_of(n, g)
	for n in spotted:
		now.enemies[n] = {"at": spotted[n].at, "seen": spotted[n].seen, "many": spotted[n].men + spotted[n].vehicles}
	var all: Dictionary = mode.story.goals() if mode.story != null and not mode.off.has("story") else {}
	for n in all:
		if _is_ours_side(all[n].side):
			now.goals[n] = all[n].state
	return now


func _state_of(n: String, g: Dictionary) -> Dictionary:
	var foe := _nearest(n)
	return {"left": g.men + g.vehicles, "start": maxi(1, _whole.get(n, g.men_at_start) + g.vehicles_at_start), "hands": who_leads(n).contains("leave it"), "close": foe[0] if not foe.is_empty() and foe[1] <= CLOSE else null}


func _remember() -> void:
	_told = _now()
	_done = []


## What has changed since the AI last heard: [lines, whether something of it can't wait].
func news(forget := false) -> Array:
	var now := _now()
	var out := _done.duplicate()
	var pressing := not out.is_empty()
	var before: Dictionary = _told.get("groups", {})
	for n in before:
		if not now.groups.has(n) or now.groups[n].left == 0:
			if before[n].left > 0:
				out.append("%s is lost." % n)
				pressing = true
	for n in now.groups:
		var g: Dictionary = now.groups[n]
		if not before.has(n):
			if g.left > 0:
				out.append("New on the field: " + _group_line(n))
				pressing = pressing or not c.led.has(n)
			continue
		if g.left < before[n].left and g.left > 0:
			out.append("%s has lost %d, %d left%s." % [n, before[n].left - g.left, g.left, ", under fire" if mode.battle.noticing != null and mode.battle.noticing.is_shot_at(n) else ""])
			pressing = pressing or before[n].left - g.left >= HURT * g.start
		if g.close != null and before[n].close == null:
			var foe := _nearest(n)
			out.append("%s has %s close by, %d m %s." % [n, foe[0] if foe[0] != "" else "an enemy", roundi(foe[1]), foe[2]])
			pressing = true
		if g.hands != before[n].hands:
			out.append("%s: %s." % [n, who_leads(n)])
			pressing = true
	var knew: Dictionary = _told.get("enemies", {})
	for n in now.enemies:
		if not knew.has(n):
			out.append("Noticed: " + _enemy_line(n))
			pressing = true
		elif Vector2(knew[n].at[0], knew[n].at[1]).distance_to(Vector2(now.enemies[n].at[0], now.enemies[n].at[1])) > FAR:
			out.append("Has moved: " + _enemy_line(n))
		elif now.enemies[n].seen and absi(knew[n].many - now.enemies[n].many) >= 3:
			out.append("You see %d of %s now, before it was %d." % [now.enemies[n].many, alias(n) if n != "" else "somebody", knew[n].many])
		elif knew[n].seen and not now.enemies[n].seen:
			out.append("Out of sight: " + _enemy_line(n))
	for n in now.goals:
		if _told.get("goals", {}).get(n) != now.goals[n] and now.goals[n] in ["open", "done", "failed"]:
			out.append("Goal %s is %s." % [n, now.goals[n]])
			pressing = true
	if forget:
		_told = now
		_done = []
	return [out, pressing]


## One line at the end of the news: how strong the side is and who has nothing to do.
func short() -> String:
	var idle := []
	var out := []
	for side in mode.battle.scenario().get("sides", {}):
		if _is_ours_side(side):
			out.append("%s: %d men" % [side, men_of(side)])
	for n in ours():
		if who_leads(n) == "waits for an order":
			idle.append(n)
	if not c.is_master() and _all_men(true) == 0:
		out.append("nobody of yours is left" + (", so bring in more or let it rest" if c.may.bring else ""))
	return "%s %s. %s %s%s" % [clock(), ", ".join(out), _mood(), balance(), " Without an order: %s." % ", ".join(idle.slice(0, 12)) if not idle.is_empty() else ""]


func cut(lines: Array) -> String:
	return _cut(lines)


static func _cut(lines: Array) -> String:
	if lines.size() > MOST_LINES:
		lines = lines.slice(0, MOST_LINES) + ["And %d more lines." % (lines.size() - MOST_LINES)]
	return "\n".join(lines)


# --- The land -------------------------------------------------------------------------------------

func ground() -> RefCounted:
	if not _looked_at_land:
		_looked_at_land = true
		var there: Dictionary = mode.land()
		var data: RefCounted = mode.load_part.call("format/map_data.gd").new()
		data.setup(mode.words_list)
		_ground = mode.load_part.call("edit/ground.gd").new()
		var plan := {"map": there.get("map", {})}
		if c.is_master():                 # or the commander would hear of places that only the mission knows
			plan["places"] = mode.battle.scenario().get("places", {})
		_ground.setup(data, plan, there.get("survey", {}), func(t): return plain(mode.battle.words(t)))
	return _ground


func spot(at) -> String:
	var text: String = ground().spot(Vector2(at[0], at[1]))
	var from := text.find(" (country.towns.")   # the name says enough, and this stands in every line
	if from > 0:
		text = text.left(from) + text.substr(text.find(")", from) + 1)
	return text
