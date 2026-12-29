extends RefCounted
## What has no sense any more once something is gone: steps that order a group that isn't there, a goal to destroy it, an area
## around it, a trigger that waits for it. Works on a copy and only says what to change, `window.gd` asks and does it.
## Whatever can't be decided here, such as an "if" with other steps inside, stays and turns up among the problems.

const LISTS := ["do", "then", "else"]          # where steps lie one after the other


## {"gone": ids that go too, "steps": how many steps, "changed": {id: the entry without them}}
func plan(scenario: Dictionary, ids: Array, mentions: RefCounted, map_data: RefCounted) -> Dictionary:
	var out := {"gone": [], "steps": 0, "changed": {}}
	var todo := ids.duplicate()
	var spots := {}                  # id of a trigger: {the steps that go: true}
	var all: Array = mentions.of(scenario)
	while not todo.is_empty():
		var lost: String = todo.pop_back()
		for m in all:
			if m.to != lost or m.id in ids or m.id in out.gone or m.has("from") or m.get("key") == true:
				continue
			var part: String = str(m.id).get_slice(".", 0)
			var goes := false
			match part:
				"goals":
					goes = m.spot in ["group", "place", "person"]
				"achievements":
					goes = m.spot in ["goal", "ending"]
				"places":
					goes = m.spot in ["around", "seen_by"]
				"events", "own_steps":
					var entry: Variant = map_data.layer_in(scenario, part).get(str(m.id).get_slice(".", 1))
					var step := _step_with(entry, m.spot)
					if step != "":
						if not spots.has(m.id):
							spots[m.id] = {}
						spots[m.id][step] = true
					elif part == "events":
						goes = _never_runs(entry, m.spot)
			if goes:
				out.gone.append(m.id)
				todo.append(m.id)
	for id in spots:
		if id in out.gone:
			continue
		var whole: Dictionary = map_data.layer_in(scenario, str(id).get_slice(".", 0))[str(id).get_slice(".", 1)].duplicate(true)
		var some: Array = spots[id].keys()
		# A step inside another one that goes needs no second look. From the back, so that places stay right.
		some = some.filter(func(s: String) -> bool: return not some.any(func(o: String) -> bool: return s.begins_with(o + ".")))
		some.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) > 0)
		for s in some:
			var at: int = s.rfind(".")
			var list: Variant = _at(whole, s.left(at))
			if list is Array and int(s.substr(at + 1)) < list.size():
				list.remove_at(int(s.substr(at + 1)))
				out.steps += 1
		if whole.get("do") is Array and whole.do.is_empty() and str(id).begins_with("events."):
			out.gone.append(id)
		else:
			out.changed[id] = whole
	return out


# The innermost step around this place, or "" if there is none or if it holds steps of its own.
func _step_with(entry: Variant, spot: String) -> String:
	var parts := spot.split(".")
	for i in range(parts.size() - 1, 0, -1):
		if parts[i].is_valid_int() and parts[i - 1] in LISTS:
			var step := ".".join(parts.slice(0, i + 1))
			var e: Variant = _at(entry, step)
			return step if e is Dictionary and not LISTS.any(func(n: String) -> bool: return e.get(n) is Array) else ""
	return ""


# True if the condition can't come true without it: it is the only one, or one of several that all have to be so.
func _never_runs(entry: Variant, spot: String) -> bool:
	var parts := spot.split(".")
	return parts[0] == "when" and not "any" in parts and not "not" in parts and not "do" in parts and entry is Dictionary


func _at(entry: Variant, spot: String) -> Variant:
	for p in spot.split("."):
		if entry is Dictionary and entry.has(p):
			entry = entry[p]
		elif entry is Array and p.is_valid_int() and int(p) < entry.size():
			entry = entry[int(p)]
		else:
			return null
	return entry
