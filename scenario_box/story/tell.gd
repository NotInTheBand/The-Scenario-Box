extends RefCounted
## Says conditions, steps and whole events as sentences, from the patterns in words.json. It knows no window: the editor
## makes its lines, nodes and lists from this, and an assistant can be told what an event does.
##
## A sentence is a list of bits: {"text": "order "}, or a blank: {"spot": "do.1.place", "field": "place", "kind": "place",
## "value": "bridge"}. A blank without a value is still to be filled, unless it has `usual`: the words for leaving it out.
## `shown` is there when the word list says how a value reads. A spot is the way to a value inside the entry.
##
## A pattern: {field} is a blank, {field|an enemy} has words for when it's left out, and what stands in [ ] is left out if
## none of its fields is there. Of a list of patterns, the first whose fields are all there is taken.

const DEEP := 12
const MOST_LINES := 40
const SEVERAL := ["all", "any"]
const ONE := {" men": " man", " vehicles": " vehicle", " players": " player", " times": " time"}      # after a 1

## Words that belong to no single condition or step. A translation of the word list brings its own under "tell" (language.gd).
const FIXED := {"and": " and ", "or": " or ", "not_true": "it isn't true that ", "turn": "turn {set} {to}", "change": "change {add} by {by}",
	"and_wait": ", and wait until it's done", "at_most": ", at most ", "unknown": "something this version doesn't know: ", "all_of": "all of ", "on": "on", "off": "off",
	"it": "whoever set it off", "seen": "who was noticed", "seen_at": "where they were noticed", "to": " to ", "otherwise": "otherwise:",
	"and_stays": ", and stays so for ", "stays": "stays so for ", "alone": ""}

var words := {}
## Called with a kind and a value, gives what people read: "lookout" becomes "Lookout".
var names: Callable
## The own steps of the mission.
var own_steps := {}

var _cut := {}              # pattern -> its pieces
var _word := RegEx.create_from_string("[A-Za-z_][A-Za-z_0-9]*")


func setup(the_words: Dictionary) -> void:
	words = the_words
	_cut = {}


func _fixed(what: String) -> String:
	return words.tell.get(what, FIXED[what]) if words.get("tell") is Dictionary else FIXED[what]


## A condition that stands alone, without "When" before it. In English that needs nothing more. In German it is no sentence by itself.
func alone(condition_text: String) -> String:
	return _fixed("alone") + condition_text


# --- What an entry is ----------------------------------------------------------------------------

## The word of a condition or step, or "" for something this version doesn't know. `part` is "conditions" or "steps".
func word_of(entry: Variant, part: String) -> String:
	if entry is Dictionary:
		var known := about_all(part)
		for key in entry:
			if known.has(key):
				return str(key)
	return ""


func about_all(part: String) -> Dictionary:
	return words[part] if words.get(part) is Dictionary else {}


func about(word: String, part: String) -> Dictionary:
	var found: Variant = about_all(part).get(word)
	return found if found is Dictionary else {}


## An own step of the mission, or one that comes with the Box.
func own_step(name: Variant) -> Dictionary:
	var ready: Variant = words.get("ready", {}).get("own_steps", {})
	for from in [own_steps, ready]:
		if name is String and from is Dictionary and from.get(name) is Dictionary:
			return from[name]
	return {}


# The sentence of a step that comes with the Box. A mission may have one of its own by the same name.
func _own_words(name: Variant) -> Variant:
	var ready: Dictionary = own_step(name) if not own_steps.get(name) is Dictionary else {}
	if ready.is_empty() and name is String:
		var came: Variant = words.get("ready", {}).get("own_steps", {}).get(name)
		if came is Dictionary and came.get("blanks") == own_steps[name].get("blanks"):
			ready = came
	return ready.get("sentence")


## Every field a word may have, with its kind: {"order": "group", "do": "order", "place": "place"}. The needed ones come first.
## What isn't built yet (`soon_fields`) is only there if this entry has it, so that it can be seen and taken out.
func fields(word: String, part: String, entry := {}) -> Dictionary:
	var out := {word: str(about(word, part).get("takes", ""))}
	for group in ["with", "may"]:
		var more: Variant = about(word, part).get(group)
		for key in more if more is Dictionary else {}:
			out[str(key)] = str(more[key])
	var later: Variant = about(word, part).get("soon_fields")
	for key in later if later is Array else []:
		if not entry.has(key):
			out.erase(key)
	if part == "steps" and word == "use":
		var blanks: Variant = own_step(entry.get("use")).get("blanks")
		for key in blanks if blanks is Dictionary else {}:
			out[str(key)] = str(blanks[key])
	return out


func needed(word: String, part: String, entry := {}) -> Array:
	if part == "steps" and word == "use":
		return fields(word, part, entry).keys()
	var with: Variant = about(word, part).get("with")
	return [word] + (with.keys() if with is Dictionary else [])


## The fields of this step that hold steps themselves, in the order in which they are read: ["then", "else"].
func inside(step: Variant) -> Array:
	var word := word_of(step, "steps")
	if word == "" or word == "use":
		return []
	var all := fields(word, "steps")
	return all.keys().filter(func(key: String) -> bool: return all[key] == "steps")


# --- Sentences -----------------------------------------------------------------------------------

## A condition: {"word", "known", "bits"}. `all`, `any` and `not` are told with what is in them, in one line.
func condition(entry: Variant, spot: String, turned := false, deep := 0) -> Dictionary:
	if entry is Dictionary and deep < DEEP:
		if entry.has("not"):
			var made := condition(entry["not"], spot + ".not", not turned, deep + 1)
			made["word"] = "not"
			return made
		for both in SEVERAL:
			if entry.get(both) is Array and not entry[both].is_empty():
				var bits := []
				# "Not all of these" is "not this, or not that".
				var between := _fixed("and") if (both == "all") != turned else _fixed("or")
				for i in entry[both].size():
					var one := condition(entry[both][i], "%s.%s.%d" % [spot, both, i], turned, deep + 1)
					var framed: bool = one.word in SEVERAL
					bits.append({"text": (between if i > 0 else "") + ("(" if framed else "")})
					bits.append_array(one.bits)
					if framed:
						bits.append({"text": ")"})
				return {"word": both, "known": true, "bits": _joined(bits)}
	return _told(entry, spot, "conditions", turned, deep)


func step(entry: Variant, spot: String) -> Dictionary:
	return _told(entry, spot, "steps", false, 0)


func goal(entry: Dictionary, spot := "") -> Dictionary:
	var word: Variant = entry.get("do")
	var known: Dictionary = about(word, "goals") if word is String else {}
	if known.is_empty():
		return {"word": "", "known": word == null, "bits": [{"spot": "do", "field": "do", "kind": "goal_word", "value": word}]}
	return {"word": word, "known": true, "bits": _bits([_fitting(known.get("sentence", word), entry)], entry, spot, fields(word, "goals"), known, 0)}


func _told(entry: Variant, spot: String, part: String, turned: bool, deep: int) -> Dictionary:
	var kind := part.trim_suffix("s")
	if entry == null or entry is Dictionary and entry.is_empty():
		return {"word": "", "known": true, "bits": [{"spot": spot, "field": "", "kind": kind, "value": null}]}
	var word := word_of(entry, part)
	if word == "":
		if entry is Dictionary and entry.keys() == ["note"]:
			return {"word": "note", "known": true, "bits": [{"text": str(entry.note)}]}
		var what: Variant = entry
		for key in entry if entry is Dictionary else {}:
			if key != "note":
				what = key
		return {"word": "", "known": false, "bits": [{"text": _fixed("unknown") + str(what).left(60)}]}
	if word in SEVERAL:
		return {"word": word, "known": true, "bits": [{"spot": spot + "." + word + ".0", "field": "", "kind": "condition", "value": null}]}
	var known := about(word, part)
	if part == "steps" and word == "order":
		entry = _with_where(entry)
	var patterns := [_fitting(known.get("sentence", _without_pattern(word, part)), entry)]
	if turned:
		patterns = [_fitting(known.sentence_not, entry)] if known.has("sentence_not") else [_fixed("not_true"), patterns[0]]
	if part == "steps" and word == "order" and entry.get("do") is String and about(entry.do, "orders").has("sentence"):
		patterns = [_fitting(about(entry.do, "orders").sentence, entry)]
	if part == "steps" and word == "set" and entry.get("to") is bool:
		patterns = [_fixed("turn")]
	if part == "steps" and word == "add" and (entry.get("by") is float or entry.get("by") is int) and entry.by < 0:
		patterns = [_fixed("change")]
	var own_words: Variant = _own_words(entry.use) if part == "steps" and word == "use" else null
	if own_words is String:
		patterns = [own_words]
	var kinds := fields(word, part, entry)
	var bits := _bits(patterns, entry, spot, kinds, known, deep)
	if part == "steps" and word == "order":
		bits = _with_verb(bits, entry, spot)
	if part == "steps" and entry.get("and_wait") is bool and entry.and_wait:
		bits.append({"text": _fixed("and_wait")})
		if entry.has("give_up"):
			bits.append_array([{"text": _fixed("at_most")}, _blank("give_up", entry, spot, kinds, known)])
	if part == "steps" and word == "use" and not own_words is String:
		for key in kinds:
			if key != "use":
				bits.append_array([{"text": ", %s " % key.replace("_", " ")}, _blank(key, entry, spot, kinds, known)])
	return {"word": word, "known": true, "bits": _joined(bits)}


# An order to go needs a place or a way. If it has neither, the place is what is still to be said.
func _with_where(entry: Dictionary) -> Dictionary:
	var needs: Variant = about(entry.do, "orders").get("needs") if entry.get("do") is String else null
	if not needs is Array or needs.is_empty() or needs.any(func(key: Variant) -> bool: return entry.has(key)):
		return entry
	return entry.merged({"place" if "place" in needs else str(needs[0]): null})


# What the group shall do is a blank as well: "order Patrol to [attack] Bridge".
func _with_verb(bits: Array, entry: Dictionary, spot: String) -> Array:
	var to := _fixed("to")
	if bits.size() < 3 or not entry.get("do") is String or bits[1].get("field") != "order" or not str(bits[2].get("text", "")).begins_with(to):
		return bits
	var verb := str(bits[2].text).trim_prefix(to).strip_edges()
	if verb == "" or verb.contains(","):
		return bits
	return bits.slice(0, 2) + [{"text": to}, {"spot": spot + ".do", "field": "do", "kind": "order", "value": entry.do, "shown": verb}] + ([{"text": " "}] if bits.size() > 3 else []) + bits.slice(3)


func _bits(patterns: Array, entry: Dictionary, spot: String, kinds: Dictionary, known: Dictionary, deep: int) -> Array:
	var bits := []
	for pattern in patterns:
		for piece in _pieces(pattern):
			# "no" is the same as not saying it.
			if piece.optional and not piece.parts.any(func(p: Dictionary) -> bool: return p.has("field") and entry.has(p.field) and not (entry[p.field] is bool and not entry[p.field])):
				continue
			for p in piece.parts:
				if p.has("text"):
					bits.append({"text": p.text})
				elif kinds.get(p.field) == "condition" and entry.get(p.field) is Dictionary and not entry[p.field].is_empty() and deep < DEEP:
					bits.append_array(condition(entry[p.field], (spot + "." if spot != "" else "") + p.field, false, deep + 1).bits)
				else:
					var one := _blank(p.field, entry, spot, kinds, known)
					if p.has("usual") and one.value == null:
						one["usual"] = p.usual
					if not one.get("usual", one.get("shown", "-")).is_empty():
						bits.append(one)
	return _joined(bits)


func _blank(field: String, entry: Dictionary, spot: String, kinds: Dictionary, known: Dictionary) -> Dictionary:
	var one := {"spot": (spot + "." if spot != "" else "") + field, "field": field, "kind": kinds.get(field, "text"), "value": entry.get(field)}
	var says: Variant = known.get("shown", {}).get(field) if known.get("shown") is Dictionary else null
	if says is Dictionary and one.value != null and says.has(str(one.value)):
		one["shown"] = str(says[str(one.value)])
	return one


# Texts beside each other become one, and where something was left out no double space stays.
static func _joined(bits: Array) -> Array:
	var out := []
	for bit in bits:
		if not bit.has("text"):
			out.append(bit)
			continue
		var text: String = bit.text
		var before := " " if out.is_empty() else (str(out.back().text) if out.back().has("text") else str(out.back().get("shown", "")))
		if before.ends_with(" "):
			text = text.trim_prefix(" ")
		if text == "":
			continue
		if not out.is_empty() and out.back().has("text"):
			out.back().text += text
		elif not out.is_empty() and (out.back().get("value") is int or out.back().get("value") is float) and out.back().value == 1:
			for several in ONE:
				if text == several or text.begins_with(several + " ") or text.begins_with(several + ","):
					text = ONE[several] + text.substr(several.length())
			out.append({"text": text})
		else:
			out.append({"text": text})
	return out


## The words of a sentence without its blanks: "order Patrol to attack Bridge".
func plain(told: Dictionary) -> String:
	var out := ""
	for bit in told.bits:
		out += str(bit.text) if bit.has("text") else shown(bit)
	return out


## What stands in a blank, or "…" if that is still to be said.
func shown(bit: Dictionary) -> String:
	if bit.has("shown"):
		return bit.shown
	if bit.value == null:
		return bit.get("usual", "…")
	return value_text(bit.kind, bit.value)


func value_text(kind: String, value: Variant) -> String:
	# A point on the ground, which only a change in a running battle has. Nobody wants to read numbers for it.
	if kind == "place" and value is Array and value.size() > 1 and (value[0] is float or value[0] is int) and names.is_valid():
		return str(names.call("point", value))
	# A point on the ground, in whole metres.
	if value is Array and value.size() == 2 and value.all(func(n: Variant) -> bool: return n is float or n is int):
		return "%d, %d" % [roundi(value[0]), roundi(value[1])]
	if value is Array:
		return ", ".join(value.slice(0, 40).map(func(one: Variant) -> String: return value_text({"groups": "group", "places": "place", "persons": "person"}.get(kind, kind), one)))
	if value is Dictionary:
		if value.get("of") is String:
			return _fixed("all_of") + value_text("side", value.of)
		return "…"
	if value is bool:
		return _fixed("on" if value else "off")
	if value is String and value.begins_with("$"):
		return _fixed(value.substr(1)) if value in ["$it", "$seen", "$seen_at"] else value.substr(1).replace("_", " ")
	if value is String and value.begins_with("="):
		return _sum_text(value.substr(1).strip_edges().left(300))
	if value is float and value == floorf(value) and absf(value) < 1e9:
		value = int(value)
	return str(names.call(kind, value)) if names.is_valid() else str(value)


# A sum with the names that people gave: "=left_north + aboard == 0" becomes "Left north + Aboard = 0".
func _sum_text(sum: String) -> String:
	for pair in [["==", "="], ["!=", "≠"], [">=", "≥"], ["<=", "≤"], ["*", "×"]]:
		sum = sum.replace(pair[0], pair[1])
	if not names.is_valid():
		return sum
	var out := ""
	var at := 0
	for found in _word.search_all(sum):
		var name := found.get_string()
		out += sum.substr(at, found.get_start() - at)
		at = found.get_end()
		var is_function := sum.substr(at).strip_edges(true, false).begins_with("(")
		var is_text: bool = out.ends_with("\"")
		out += name if is_function or name in ["and", "or", "not", "true", "false"] else str(names.call("group_or_side" if is_text else "value", name))
	return out + sum.substr(at)


## A whole event in two lines: {"when", "then"}.
func event(entry: Dictionary) -> Dictionary:
	var bits := event_bits(entry)
	return {"when": plain({"bits": bits.when}), "then": plain({"bits": bits.then})}


## The same as bits, so that names can look different from the words around them.
func event_bits(entry: Dictionary) -> Dictionary:
	var when: Array = condition(entry.get("when"), "when").bits.duplicate()
	if entry.get("stays_true") != null:
		when.append_array([{"text": _fixed("and_stays")}, {"spot": "stays_true", "field": "stays_true", "kind": "time", "value": entry.stays_true}])
	var said := []
	_say_steps(entry.get("do"), said, 0)
	var then := []
	for i in mini(said.size(), 8):
		if i > 0:
			then.append({"text": ", "})
		then.append_array(said[i])
	if said.size() > 8:
		then.append({"text": " …"})
	return {"when": when, "then": then}


## An event as short lines, for people who read many of them: {"when", "then"}, each [{"join", "deep", "bits"}]. `join` is "", "and",
## "or" or "either". Conditions inside of others and the steps of an "if" stand further in.
func event_lines(entry: Dictionary) -> Dictionary:
	var when := []
	_condition_lines(entry.get("when"), "when", when, "", 0, false)
	if entry.get("stays_true") != null and not when.is_empty():
		when.append({"join": "and", "deep": 0, "bits": [{"text": _fixed("stays")}, {"spot": "stays_true", "field": "stays_true", "kind": "time", "value": entry.stays_true}]})
	var then := []
	_step_lines(entry.get("do"), then, 0)
	return {"when": when, "then": then}


func _condition_lines(entry: Variant, spot: String, into: Array, join: String, deep: int, turned: bool) -> void:
	for both in SEVERAL:
		if entry is Dictionary and entry.get(both) is Array and entry[both].size() > 1 and deep < 1 and not turned:
			var inner := deep + (1 if not into.is_empty() or join != "" else 0)
			for i in entry[both].size():
				if into.size() > MOST_LINES:
					return
				var word: String = join if i == 0 and inner == deep else ("and" if both == "all" else "or") if i > 0 else "either" if both == "any" else ""
				# The first of a group inside carries both words: "and either".
				if i == 0 and inner > deep:
					word = (join + " " + word).strip_edges()
				_condition_lines(entry[both][i], "%s.%s.%d" % [spot, both, i], into, word, inner, false)
			return
	into.append({"join": join, "deep": deep, "bits": condition(entry, spot, turned).bits})


# Steps without anything inside follow each other in one line. What has steps inside begins a line of its own.
func _step_lines(list: Variant, into: Array, deep: int) -> void:
	var run := []
	for one in list if list is Array and deep < DEEP else []:
		if into.size() > MOST_LINES:
			break
		var word := word_of(one, "steps")
		if word == "aside" or one is Dictionary and one.keys() == ["note"]:
			continue
		var bits: Array = step(one, "do").bits
		var within := inside(one)
		if within.is_empty():
			run += bits if run.is_empty() else [{"text": ", "}] + bits
			continue
		if not run.is_empty():
			into.append({"join": "", "deep": deep, "bits": _joined(run)})
			run = []
		into.append({"join": "", "deep": deep, "bits": _joined(bits + [{"text": ":"}])})
		for key in within:
			if one.get(key) is Array and not one[key].is_empty():
				if key == "else":
					into.append({"join": "", "deep": deep, "bits": [{"text": _fixed("otherwise")}]})
				_step_lines(one[key], into, deep + 1)
	if not run.is_empty():
		into.append({"join": "", "deep": deep, "bits": _joined(run)})


func _say_steps(list: Variant, said: Array, deep: int) -> void:
	for one in list if list is Array and deep < DEEP else []:
		if said.size() > 8:
			return
		var word := word_of(one, "steps")
		if word == "aside" or one is Dictionary and one.keys() == ["note"]:
			continue
		said.append(step(one, "do").bits)
		for key in inside(one):
			_say_steps(one.get(key), said, deep + 1)


# --- The list "Add a step" -----------------------------------------------------------------------

## [{"word", "text", "about", "under"}], in the order of the word list. What isn't built yet is left out.
func menu(part: String) -> Array:
	var out := []
	for word in about_all(part):
		var known := about(word, part)
		if known.is_empty() or known.get("soon", false) or word == "use":
			continue
		out.append({"word": word, "text": title(word, part), "about": str(known.get("says", "")).replace("`", ""), "under": str(known.get("under", ""))})
	return out


func title(word: String, part: String) -> String:
	return str(about(word, part).get("menu", word.replace("_", " ").capitalize()))


# --- Patterns ------------------------------------------------------------------------------------

# Of several patterns, the first one whose fields are all there, or else the last.
func _fitting(patterns: Variant, entry: Dictionary) -> String:
	for pattern in patterns if patterns is Array else []:
		if _pieces(str(pattern)).all(func(piece: Dictionary) -> bool:
				return piece.optional or piece.parts.all(func(p: Dictionary) -> bool: return not p.has("field") or p.has("usual") or entry.has(p.field))):
			return str(pattern)
	return str(patterns.back() if patterns is Array and not patterns.is_empty() else patterns)


# A word from somewhere else, without a sentence: its name and its blanks.
func _without_pattern(word: String, part: String) -> String:
	var out := word.replace("_", " ") + " {" + word + "}"
	for key in fields(word, part):
		if key != word:
			out += "[, %s {%s}]" % [key.replace("_", " "), key]
	return out


## [{"optional", "parts": [{"text"} or {"field", "usual"}]}]
func _pieces(pattern: String) -> Array:
	if _cut.has(pattern):
		return _cut[pattern]
	var out := []
	var rest := pattern.left(400)
	while rest != "":
		var optional := rest[0] == "["
		var end := rest.find("]" if optional else "[")
		if end < 0:
			end = rest.length()
		var inner := rest.substr(1, end - 1) if optional else rest.left(end)
		rest = rest.substr(end + int(optional))
		var parts := []
		while inner != "":
			var from := inner.find("{")
			var to := inner.find("}")
			if from != 0 or to < 0:
				parts.append({"text": inner if from <= 0 else inner.left(from)})
				inner = "" if from <= 0 else inner.substr(from)
				continue
			var name := inner.substr(1, to - 1)
			parts.append({"field": name.get_slice("|", 0), "usual": name.substr(name.find("|") + 1)} if name.contains("|") else {"field": name})
			inner = inner.substr(to + 1)
		out.append({"optional": optional, "parts": parts})
	_cut[pattern] = out
	return out
