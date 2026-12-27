extends RefCounted
## What a maker can't see in a single trigger: which others lead to it, which it leads to, and how long after its beginning each
## step comes. All of it is worked out from the mission each time and never saved.

const MOST := 6                     # rows under one heading
const MOST_STEPS := 2000            # looked at for one trigger. Own steps that use each other would add up without end

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var mission: RefCounted:
	get: return window.mission

var _looked := 0


func say(key: String, with := {}) -> String:
	return look.say("map.leads." + key, with)


## {"before", "after"}: [{"id", "words"}] for the triggers on each side of this one. One that is tied to it twice stands there once.
func around(id: String) -> Dictionary:
	var out := {"before": [], "after": []}
	if mission.part_of(id) != "events":
		return out
	var seen := {}
	for l in window.links.links(mission.edits.scenario):
		for way in [["before", l.to, l.from], ["after", l.from, l.to]]:
			if way[1] != mission.name_of(id):
				continue
			var key := "%s %s" % [way[0], way[2]]
			var words := say("%s.%s" % [way[0], l.why], {"what": _named(l)})
			if not seen.has(key):
				seen[key] = {"id": "events." + str(way[2]), "words": words}
				out[way[0]].append(seen[key])
			elif not words in seen[key].words:
				seen[key].words = (seen[key].words + ", " + words).left(160)
	return out


func _named(l: Dictionary) -> String:
	match l.why:
		"value", "answer": return mission.title("values." + l.name) if mission.value_of(l.name) != null else mission.readable(l.name)
		"ran", "event": return mission.title("events." + l.name)
		"warned": return mission.shown("group", l.name)
	return mission.shown(l.why, l.name)


## Both lists as rows that a click opens, for the panel of a trigger.
func fill(id: String, all: VBoxContainer) -> void:
	var found := around(id)
	for way in ["before", "after"]:
		if found[way].is_empty():
			continue
		all.add_child(look.gap(4))
		all.add_child(look.heading(say(way)))
		for one in found[way].slice(0, MOST):
			var row: Button = parts.button(mission.title(one.id), window.choose_thing.bind(one.id), "left" if way == "before" else "right", say("open"))
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.clip_text = true
			row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			all.add_child(row)
			all.add_child(look.paragraph(one.words, 2, 13, look.FAINT))
		if found[way].size() > MOST:
			all.add_child(look.label(look.say("map.group.more", {"count": found[way].size() - MOST}), 13, look.FAINT))


## A trigger as "When" and "Then" below each other, each of its conditions in a line of its own. For a step of the maker's own
## there is only what it does. `most` lines of each, and then how many more there are.
func told(id: String, size: int, most := 7) -> VBoxContainer:
	var lines: Dictionary = window.tell.event_lines(mission.entry(id))
	var all: VBoxContainer = look.column(0)
	var wide := 0.0
	for word in ["map.nodes.when", "map.nodes.then", "map.lines.and"]:
		wide = maxf(wide, _wide(look.say(word), size))
	for part in ["when", "then"]:
		if part == "when" and mission.part_of(id) != "events":
			continue
		for i in lines[part].size():
			var line: Dictionary = lines[part][i]
			var row: HBoxContainer = look.row(0)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var join := " ".join(Array(line.join.split(" ", false)).map(func(w: String) -> String: return look.say("map.lines." + w).to_lower()))
			var head: Label = look.label(look.say("map.nodes." + part) if i == 0 else join if line.deep == 0 else "", size, look.FAINT)
			head.custom_minimum_size.x = wide + 18.0 * line.deep
			head.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			row.add_child(head)
			if i == most - 1 and lines[part].size() > most:
				row.add_child(look.label(look.say("map.group.more", {"count": lines[part].size() - i}), size, look.FAINT))
				all.add_child(row)
				break
			if line.deep > 0 and join != "":
				var word: Label = look.label(join, size, look.FAINT)
				word.custom_minimum_size.x = _wide(look.say("map.lines.and") + " " + look.say("map.lines.either"), size)
				word.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				row.add_child(word)
			row.add_child(parts.sentence(line.bits, size, look.SOFT, look.INK, window.tell.shown))
			all.add_child(row)
	return all


func _wide(word: String, size: int) -> float:
	return look.font(450).get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(size)).x + 8


# --- How long things take ------------------------------------------------------------------------

## About how many seconds a talk lasts without its question. Recordings can make it longer or shorter.
func talk_seconds(talk: Variant) -> float:
	var all := 0.0
	for line in talk.lines.slice(0, 200) if talk is Dictionary and talk.get("lines") is Array else []:
		if line is Dictionary:
			all += window.scripts["format/reader.gd"].seconds_for(mission.read(str(line.get("say", ""))).length())
	return all


## For each of these steps, how many seconds after the first one it begins, or -1 from where nobody can say: after waiting for
## something to happen, or for an answer.
func times(steps: Variant) -> Array:
	var out := []
	var now := 0.0
	_looked = 0
	for one in steps if steps is Array else []:
		out.append(now)
		if now >= 0.0:
			var long := _lasts(one, 0)
			now = now + long if long >= 0.0 else -1.0
	return out


func _lasts(step: Variant, deep: int) -> float:
	_looked += 1
	if _looked > MOST_STEPS:
		return -1.0
	if not step is Dictionary or step.has("aside"):
		return 0.0
	var word: String = window.tell.word_of(step, "steps")
	match word:
		"wait":
			return _seconds(step.wait) if not step.has("up_to") else -1.0
		"talk":
			var talk: Variant = mission.entry("talks." + step.talk) if step.talk is String else null
			return -1.0 if not talk is Dictionary or talk.get("then_ask") is Dictionary else talk_seconds(talk)
		"use":
			var own: Variant = window.tell.own_step(step.use)
			return _all_of(own.get("do"), deep) if own is Dictionary else -1.0
	if window.tell.about(word, "steps").get("waits", false) or mission._yes(step.get("and_wait")):
		return -1.0
	for key in window.tell.inside(step):
		if _all_of(step.get(key), deep) != 0.0:
			return -1.0
	return 0.0


func _all_of(steps: Variant, deep: int) -> float:
	var all := 0.0
	for one in steps if steps is Array else []:
		var long := _lasts(one, deep + 1) if deep < 8 else -1.0
		if long < 0.0:
			return -1.0
		all += long
	return all


# "1:30" as seconds, or -1 for a blank or a sum.
static func _seconds(time: Variant) -> float:
	if time is float or time is int:
		return float(time)
	if not time is String or not time.contains(":") or not time.replace(":", "").is_valid_int():
		return -1.0
	return int(time.get_slice(":", 0)) * 60.0 + int(time.get_slice(":", 1))
