extends RefCounted
# What a run of `play_through.gd` shows about a mission, apart from how it ends: long stretches in which nothing is said or
# shown, goals that are still open at the end, and what comes of it if the players do nothing at all. It only reads.
#
# Nobody fights in a dry run and men walk straight ahead, so times are rough. That is why a silence counts only from QUIET on,
# although a mission should have something for its players about every 90 seconds.

const QUIET := 150.0
const LASTING := ["hold", "survive", "keep_alive"]
const REACH := 80.0         # metres from which it can come to a fight
const MOST_QUIET := 3            # the longest ones
# What keeps players busy without a word: a fight, or somebody who has noticed them.
const FIGHTS := ["lose", "kill", "wipe_out", "notice", "shot", "wound", "capture", "ruin"]
const SHOWN := ["line", "card", "ask", "goal", "answered", "end"]
const DONE := ["mark", "look", "show", "explode", "fire", "smoke", "collapse", "music"]


## [{from, to}] in seconds, the longest first: nothing said, shown or fought about. `plan` is what the run let happen.
static func silences(seen: Array, plan: Dictionary, end: float) -> Array:
	var times := [0.0, end]
	for one in seen:
		if SHOWN.any(func(k: String) -> bool: return one.has(k)) or one.get("state") == "ready" or one.get("does") is Dictionary and DONE.any(func(k: String) -> bool: return one.does.has(k)):
			times.append(float(one.t))
	for x in plan.get("then", []):
		if not x.has("walk") and x.get("at") is String:
			times.append(float(x.at.get_slice(":", 0)) * 60.0 + float(x.at.get_slice(":", 1)))
	times.sort()
	var out := []
	for i in range(1, times.size()):
		if times[i] - times[i - 1] >= QUIET and times[i] <= end:
			out.append({"from": times[i - 1], "to": times[i]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.to - a.from > b.to - b.from)
	return out.slice(0, MOST_QUIET)


## Who was sent somewhere that no way leads to, once for each group.
static func no_way(seen: Array) -> Array:
	var out := {}
	for one in seen:
		if one.has("no_way") and not out.has(one.no_way):
			out[one.no_way] = one
	return out.values().slice(0, MOST_QUIET)


## Enemies whom the players had to destroy, who got away, and who never came near any of theirs on the way: [{group, far}]. `tracks` says
## where each group was, as points.
static func passed_nobody(s: Dictionary, report: Dictionary, tracks: Dictionary) -> Array:
	var out := []
	var goals: Dictionary = s.get("goals", {})
	for n in report.goals:
		var g: Variant = goals.get(n)
		if report.goals[n] != "failed" or not g is Dictionary or g.get("do") != "destroy" or not tracks.has(g.get("group")) or tracks[g.group].size() < 3:
			continue
		var far := INF
		for other in tracks:
			if s.groups.has(other) and s.groups[other].side != s.groups[g.group].side:
				for p: Vector2 in tracks[other]:
					for i in range(1, tracks[g.group].size()):
						far = minf(far, p.distance_to(Geometry2D.get_closest_point_to_segment(p, tracks[g.group][i - 1], tracks[g.group][i])))
		if far > REACH and far < INF:
			out.append({"group": g.group, "far": far})
	return out.slice(0, MOST_QUIET)


## Goals that count and are still open although their side has won. Players read them on the closing screen and wonder.
static func left_open(s: Dictionary, report: Dictionary) -> Array:
	if not report.ended or report.result != "won":
		return []
	var first := ""
	for n in s.get("sides", {}):
		if first == "" and s.sides[n].get("led_by") == "players":
			first = n
	return report.goals.keys().filter(func(n: String) -> bool:
		var g: Variant = s.get("goals", {}).get(n)
		return report.goals[n] == "open" and g is Dictionary and g.get("side", first) == first and not g.get("optional", false) and not g.get("unless_failed", false) \
			and not g.get("do") in LASTING)


## A plan in which the players do nothing: nobody moves, answers or calls. What was picked before the battle stays.
static func idle(plan: Dictionary) -> Dictionary:
	var out := plan.duplicate(true)
	for key in ["then", "answers", "expect"]:
		out.erase(key)
	out["then"] = []
	out["answers"] = {}
	return out


## What an idle run came to: "lost", "goes_on" (nothing ends it), "holds" (won, but somebody came or they only had to last, and
## nobody fights here) or "won", which means that players win without doing anything.
static func idle_result(s: Dictionary, report: Dictionary, seen: Array) -> String:
	if not report.ended:
		return "goes_on"
	if report.result != "won":
		return "lost"
	var came: bool = seen.any(func(one: Dictionary) -> bool: return one.get("does") is Dictionary and one.does.has("send") or one.has("order"))
	return "holds" if came or report.goals.keys().any(func(n: String) -> bool:
		var g: Variant = s.get("goals", {}).get(n)
		return report.goals[n] == "done" and g is Dictionary and (g.get("do") in LASTING or g.get("unless_failed", false))) else "won"
