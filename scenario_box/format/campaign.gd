extends RefCounted
## Where the ways of a campaign lead, and how far the player has come in each. That is in a file of our own, away from the
## game's saved war: {"<pack>/<campaign>": {"mission", "remember", "last"}}. Nothing in it is trusted, and what doesn't fit
## the campaign any more counts as not there.

const FILE := "user://scenario_box/campaigns.json"
const MOST_BYTES := 4000000

var load_part: Callable
var file := FILE


## What an ending leads to: {campaign, mission, to}. `to` is a mission, "end" or "retry". Empty if the scenario is in no
## campaign. `playing` is what `start` said.
func leads(playing: Dictionary, reader, ending: String, won: bool, remember: Dictionary) -> Dictionary:
	for n in reader.campaigns:
		if str(playing.get("campaign", n)) != n:
			continue
		var missions: Dictionary = reader.campaigns[n].missions
		for m in missions:
			# The checker looks only at missions that a path leads to, so another may have any shape.
			var mission = missions[m]
			if not mission is Dictionary or str(mission.get("scenario", "")) != playing.scenario or str(playing.get("mission", m)) != m \
					or not mission.get("next") is Array or not mission.next.all(func(way): return way is Dictionary and way.get("if", {}) is Dictionary):
				continue
			var to := _way(mission.next, ending, "won" if won else "lost", remember)
			if to == "end" or scenario_of(reader, n, to) != "":
				return {"campaign": n, "mission": m, "to": to}
			return {"campaign": n, "mission": m, "to": "retry"}
	return {}


## The scenario of a mission, or "" if there is none.
static func scenario_of(reader, campaign: String, mission: String) -> String:
	var missions = reader.campaigns.get(campaign, {}).get("missions")
	var m = missions.get(mission) if missions is Dictionary else null
	var scenario := str(m.get("scenario", "")) if m is Dictionary else ""
	return scenario if reader.scenarios.has(scenario) else ""


## How far the campaigns of a pack have come: {campaign: {mission, scenario, remember, last}}.
func where(id: String, reader) -> Dictionary:
	var out := {}
	var all := _read()
	for n in reader.campaigns:
		var kept = all.get("%s/%s" % [id, n])
		if not kept is Dictionary or not kept.get("mission") is String or not kept.get("remember") is Dictionary:
			continue
		var scenario := scenario_of(reader, n, kept.mission)
		if scenario == "":
			continue
		var last = kept.get("last")
		out[n] = {"mission": kept.mission, "scenario": scenario, "remember": _fitting(kept.remember, reader.campaigns[n].get("remember")),
			"last": last if last is float and is_finite(last) else 0.0}
	return out


## What a start from the page takes along if a campaign goes on with this scenario, or {}.
func start_of(id: String, reader, scenario: String) -> Dictionary:
	var out := {}
	var newest := -1.0
	var all := where(id, reader)
	for n in all:
		if all[n].scenario == scenario and all[n].last > newest:
			newest = all[n].last
			out = {"campaign": n, "mission": all[n].mission, "remember": all[n].remember}
	return out


## After a mission. Only the one at which the campaign stands takes it further, or its first one if it stands nowhere.
## So playing an old mission again costs nothing. False if it couldn't be written down.
func ended(id: String, reader, step: Dictionary, remember: Dictionary) -> bool:
	var at := str(where(id, reader).get(step.campaign, {}).get("mission", reader.campaigns[step.campaign].get("start", "")))
	if step.mission != at or step.to == "retry":
		return true
	return _put(id, step.campaign, step.to, remember)


## The mission at which the campaign stands, if "Next" after this one would go on from an older place. Otherwise "".
## Whichever older mission it is: once the player is back where the campaign stands, what it remembers would be replaced.
func anew(id: String, reader, step: Dictionary) -> String:
	var kept: Dictionary = where(id, reader).get(step.campaign, {})
	return kept.mission if not kept.is_empty() and step.mission != kept.mission else ""


## The player goes on after an older mission, although the campaign stood somewhere else.
func begin_anew(id: String, campaign: String, mission: String, remember: Dictionary) -> bool:
	return _put(id, campaign, mission, remember)


func _put(id: String, campaign: String, mission: String, remember: Dictionary) -> bool:
	var writer = load_part.call("format/writer.gd").new()
	var was: Dictionary = writer.own(file, MOST_BYTES)
	var all: Dictionary = was.data
	var key := "%s/%s" % [id, campaign]
	if mission == "end":
		if not all.erase(key):
			return was.state != "shut"
	else:
		all[key] = {"mission": mission, "remember": remember.duplicate(true), "last": Time.get_unix_time_from_system()}
	return writer.save_own(file, all, was.state)


func _read() -> Dictionary:
	return load_part.call("format/writer.gd").own(file, MOST_BYTES).data


# Only what the campaign knows, of the right kind and within its limits. The rest begins with its start value.
static func _fitting(kept: Dictionary, declared) -> Dictionary:
	var out := {}
	for n in declared if declared is Dictionary else {}:
		var about = declared[n]
		if not about is Dictionary or not kept.has(n):
			continue
		var value = kept[n]
		match about.get("type"):
			"switch":
				if value is bool:
					out[n] = value
			"number":
				# The page asks this about packs with mistakes, too.
				var limits := [about.get("least", -INF), about.get("most", INF)]
				if value is float and is_finite(value) and limits.all(func(x): return x is float or x is int):
					out[n] = clampf(value, limits[0], limits[1])
			"word":
				if value is String and about.get("of") is Array and value in about.of:
					out[n] = value
	return out


# What is written for this very ending goes before what holds for every "won" or "lost".
static func _way(ways: Array, ending: String, result: String, remember: Dictionary) -> String:
	for how in [ending, result]:
		for way in ways:
			if str(way.get("ended", "")) == how and (not way.has("if") or _is_so(way["if"], remember)):
				return str(way.get("to", ""))
	return ""


# Like the condition `value` in a scenario.
static func _is_so(asked: Dictionary, remember: Dictionary) -> bool:
	var value = remember.get(str(asked.get("value", "")))
	if asked.has("equals"):
		# A sum in a scenario gives 3, and the file says 3.0.
		if [value, asked.equals].all(func(x): return x is float or x is int):
			return is_equal_approx(value, asked.equals)
		return str(value) == str(asked.equals) if typeof(value) != typeof(asked.equals) else value == asked.equals
	if asked.has("at_least") or asked.has("at_most"):
		if not [asked.get("at_least", 0.0), asked.get("at_most", 0.0)].all(func(x): return x is float or x is int):
			return false
		return (value is float or value is int) and value >= float(asked.get("at_least", -INF)) and value <= float(asked.get("at_most", INF))
	return value is bool and value
