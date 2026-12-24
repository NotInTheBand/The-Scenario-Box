extends RefCounted
## What an AI commander sees of the running battle, in words. As the commander of a side it's only what that side knows: its own
## units, and the enemies its men have noticed. As the game master it's everything.
##
## No names of players and nothing they wrote ever stands in here. Texts of the scenario come from a stranger, so they are
## shortened and stand in quotes.

const FORGET := 240.0            # seconds of battle for which an enemy whom nobody sees any more is still told
const FAR := 60.0                # metres an enemy has to move before it's told again
const HURT := 0.25               # the part of a group that has to fall before it is news at once
const THERE := 40.0              # metres from the aim that count as having got there
const MOST_LINES := 90

var c                            # commander.gd
var mode
var spotted := {}                # enemy group -> {"men", "vehicles", "at", "seen", "time", "side"}, as our side knows it

var _ground: RefCounted          # edit/ground.gd, for the land
var _looked_at_land := false
var _told := {}                  # what the AI has heard of last: {"groups", "enemies", "goals"}
var _doing := {}                 # group -> {"text", "at"}: what the AI told it to do, until it is done
var _done := []                  # lines about that, not told yet


func setup(commander, mode_) -> void:
	c = commander
	mode = mode_


func begin() -> void:
	spotted = {}
	_told = {}
	_doing = {}
	_done = []
	_ground = null
	_looked_at_land = false
	_remember()


# --- Looking -----------------------------------------------------------------------------------

## Once a second. What the men know is worked out by watch.gd anyway; this only asks for it.
func sample() -> void:
	var now: float = mode.battle.time()
	for n in _doing.keys():
		if not mode.control.has_order(n):
			_note_done(n)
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


func _note_done(n: String) -> void:
	var had: Dictionary = _doing[n]
	_doing.erase(n)
	var g := group(n)
	if g.is_empty() or g.men + g.vehicles == 0 or c.theirs.has(n):
		return                       # told as lost or as somebody else's anyway
	var far := ""
	if not had.at.is_empty() and g.at != null:
		var left := Vector2(g.at[0], g.at[1]).distance_to(Vector2(had.at[0], had.at[1]))
		far = "" if left <= THERE else ", but it is still %d m away from there" % roundi(left)
	_done.append("%s is through with \"%s\"%s." % [n, had.text, far])


## The AI has told it something. `at` is where to, or [].
func told_to(n: String, text: String, at: Array) -> void:
	_doing[n] = {"text": text, "at": at}


func groups() -> Dictionary:
	return mode.battle.scenario().get("groups", {})


func _side_of(n: String) -> String:
	return str(groups().get(n, {}).get("side", ""))


func _is_ours_side(side: String) -> bool:
	return c.is_master() or side in c.sides


## The groups on the field that the AI has to do with.
func ours() -> Array:
	return groups().keys().filter(func(n): return _is_ours_side(_side_of(n)) and mode.engine().about_group(n).get("is") == "here")


func group(n: String) -> Dictionary:
	return mode.battle.about(n)


func men_of(side: String) -> int:
	var sum := 0
	for n in groups():
		if _side_of(n) == side:
			sum += int(group(n).get("men", 0))
	return sum


## Where a side stands: the middle of its men, or [].
func middle_of(side: String) -> Array:
	var sum := Vector2.ZERO
	var many := 0
	for n in groups():
		var g := group(n) if _side_of(n) == side else {}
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

func look() -> String:
	var out := []
	if c.is_master():
		out.append("You are the game master of this battle. You see everything on every side.")
	else:
		out.append("You command %s in this battle. You know only what your own men know." % " and ".join(c.sides.map(_side_title)))
	out.append(clock())
	out.append_array(c.wants())
	out.append("")
	var s: Dictionary = mode.battle.scenario()
	for side in s.get("sides", {}):
		if not _is_ours_side(side):
			continue
		var mine := ours().filter(func(n): return _side_of(n) == side)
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
		for n in spotted:
			out.append("- " + _enemy_line(n))
	out.append_array(_goals())
	var there := places()
	if not there.is_empty():
		out.append("PLACES: " + "; ".join(there.keys().slice(0, 30).map(_place_line)))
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
	var parts := ["%s (%s)" % [n, said(mode.units.called(n))], _strength(g)]
	if g.at != null:
		parts.append("at " + spot(g.at))
	var order: Dictionary = about.get("order", {})
	if not order.is_empty():
		parts.append(_order(order) + (", then %d more" % about.queue.size() if not about.get("queue", []).is_empty() else ""))
	if mode.battle.noticing != null and mode.battle.noticing.is_shot_at(n):
		parts.append("UNDER FIRE")
	parts.append(who_leads(n))
	return "; ".join(parts)


func _strength(g: Dictionary) -> String:
	var out := []
	if g.men_at_start > 0:
		out.append("%d of %d men" % [g.men, g.men_at_start])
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
	return "%s: %s at %s, %s" % [n if n != "" else "somebody", " and ".join(out), spot(e.at), "in sight" if e.seen else "heard or last seen %d s ago" % ago]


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
	return n + (" %s" % name_ if name_ != "\"\"" else "") + (" [%d, %d]" % [roundi(at.x), roundi(at.z)] if at.is_finite() else "")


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
		if not g.is_empty():
			now.groups[n] = {"left": g.men + g.vehicles, "start": maxi(1, g.men_at_start + g.vehicles_at_start), "hands": who_leads(n).contains("leave it")}
	for n in spotted:
		now.enemies[n] = {"at": spotted[n].at, "seen": spotted[n].seen}
	var all: Dictionary = mode.story.goals() if mode.story != null and not mode.off.has("story") else {}
	for n in all:
		if _is_ours_side(all[n].side):
			now.goals[n] = all[n].state
	return now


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
			out.append("%s has lost %d, %d of %d left%s." % [n, before[n].left - g.left, g.left, g.start, ", under fire" if mode.battle.noticing != null and mode.battle.noticing.is_shot_at(n) else ""])
			pressing = pressing or before[n].left - g.left >= HURT * g.start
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
	return "%s %s.%s" % [clock(), ", ".join(out), " Without an order: %s." % ", ".join(idle.slice(0, 12)) if not idle.is_empty() else ""]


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
	return ground().spot(Vector2(at[0], at[1]))
