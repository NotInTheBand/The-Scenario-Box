extends RefCounted
## Where the ways of a campaign lead, and how far the player has come in each. That is in a file of our own, away from the
## game's saved war: {"<pack>/<campaign>": {"mission", "remember", "gone", "last"}}. Nothing in it is trusted, and what doesn't fit
## the campaign any more counts as not there.

const FILE := "user://scenario_box/campaigns.json"
const MOST_BYTES := 4000000

var load_part: Callable
var file := FILE


## What an ending leads to: {campaign, mission, to}, and "gone" if somebody whom the campaign carries along has died. `to` is a
## mission, "end" or "retry". Empty if the scenario is in no campaign. `playing` is what `start` said, `people` how everybody is.
func leads(playing: Dictionary, reader, ending: String, won: bool, remember: Dictionary, people := {}) -> Dictionary:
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
			var to := _way(reader, mission.next, ending, "won" if won else "lost", remember)
			if to == "end" or scenario_of(reader, n, to) != "":
				var step := {"campaign": n, "mission": m, "to": to}
				var gone := _gone(reader.campaigns[n], playing.get("gone", {}), people)
				return step if gone.is_empty() else step.merged({"gone": gone})
			return {"campaign": n, "mission": m, "to": "retry"}
	return {}


## The scenario of a mission, or "" if there is none.
static func scenario_of(reader, campaign: String, mission: String) -> String:
	var missions = reader.campaigns.get(campaign, {}).get("missions")
	var m = missions.get(mission) if missions is Dictionary else null
	var scenario := str(m.get("scenario", "")) if m is Dictionary else ""
	return scenario if reader.scenarios.has(scenario) else ""


## Which mission of a campaign each scenario is: {scenario: {"campaign" (its title), "number", "of", "fork"}}. `number` counts
## the missions on the shortest way there, so two that stand in for one another have the same, and `fork` is true for them.
static func chapters(reader) -> Dictionary:
	var out := {}
	for n in reader.campaigns:
		var missions = reader.campaigns[n].get("missions")
		var next := [str(reader.campaigns[n].get("start", ""))]
		var seen := {}
		var mine := {}
		var number := 0
		while missions is Dictionary and not next.is_empty():
			var here := next
			next = []
			var any := false
			for m in here:
				if seen.has(m) or not missions.get(m) is Dictionary:
					continue
				seen[m] = true
				var scenario := scenario_of(reader, n, m)
				if scenario != "" and not mine.has(scenario) and not out.has(scenario):
					mine[scenario] = number + 1
					any = true
				for way in missions[m].next if missions[m].get("next") is Array else []:
					if way is Dictionary:
						next.append(str(way.get("to", "")))
			number += 1 if any else 0
		var numbers := mine.values()
		for scenario in mine:
			out[scenario] = {"campaign": reader.words(reader.campaigns[n].get("title", n)), "number": mine[scenario], "of": number, "fork": numbers.count(mine[scenario]) > 1}
	return out


## How far the campaigns of a pack have come: {campaign: {mission, scenario, remember, last}}, and "gone" if somebody has died.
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
		var gone := _gone(reader.campaigns[n], kept.gone if kept.get("gone") is Dictionary else {}, {})
		if not gone.is_empty():
			out[n]["gone"] = gone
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
			if all[n].has("gone"):
				out["gone"] = all[n].gone
	return out


## After a mission. Only the one at which the campaign stands takes it further, or its first one if it stands nowhere.
## So playing an old mission again costs nothing. False if it couldn't be written down.
func ended(id: String, reader, step: Dictionary, remember: Dictionary) -> bool:
	var at := str(where(id, reader).get(step.campaign, {}).get("mission", reader.campaigns[step.campaign].get("start", "")))
	if step.mission != at or step.to == "retry":
		return true
	return _put(id, step.campaign, step.to, remember, step.get("gone", {}))


## The mission at which the campaign stands, if "Next" after this one would go on from an older place. Otherwise "".
## Whichever older mission it is: once the player is back where the campaign stands, what it remembers would be replaced.
func anew(id: String, reader, step: Dictionary) -> String:
	var kept: Dictionary = where(id, reader).get(step.campaign, {})
	return kept.mission if not kept.is_empty() and step.mission != kept.mission else ""


## The player goes on after an older mission, although the campaign stood somewhere else.
func begin_anew(id: String, campaign: String, mission: String, remember: Dictionary, gone := {}) -> bool:
	return _put(id, campaign, mission, remember, gone)


func _put(id: String, campaign: String, mission: String, remember: Dictionary, gone: Dictionary) -> bool:
	var writer = load_part.call("format/writer.gd").new()
	var was: Dictionary = writer.own(file, MOST_BYTES)
	var all: Dictionary = was.data
	var key := "%s/%s" % [id, campaign]
	if mission == "end":
		if not all.erase(key):
			return was.state != "shut"
	else:
		all[key] = {"mission": mission, "remember": remember.duplicate(true), "last": Time.get_unix_time_from_system()}
		if not gone.is_empty():
			all[key]["gone"] = gone.duplicate()
	return writer.save_own(file, all, was.state)


func _read() -> Dictionary:
	return load_part.call("format/writer.gd").own(file, MOST_BYTES).data


# Who doesn't come along any more: those who were gone before and those who have died now, if the campaign carries them.
# {person: "gone" or "replaced"}. With "wounded" everybody comes back.
static func _gone(campaign: Dictionary, before: Dictionary, people: Dictionary) -> Dictionary:
	var carry = campaign.get("carry")
	if not carry is Dictionary or not carry.get("people") is Array or not carry.get("if_dead", "gone") in ["gone", "replaced"]:
		return {}
	var out := {}
	for p in carry.people:
		if before.has(p) or str(people.get(p, "")) == "dead":
			out[p] = carry.get("if_dead", "gone")
	return out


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
static func _way(reader, ways: Array, ending: String, result: String, remember: Dictionary) -> String:
	for how in [ending, result]:
		for way in ways:
			if str(way.get("ended", "")) == how and (not way.has("if") or reader.fits(way["if"], remember)):
				return str(way.get("to", ""))
	return ""
