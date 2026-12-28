extends RefCounted
## The mission script: a small part of Lua, read into the same events that the nodes, the sentences and the engine use,
## and written back from them. No script ever runs: reading makes data, and the engine only knows the data.
##
## read(text)   -> {"events", "own_steps", "values", "lines", "found"}. Use the result only if `found` is empty.
## write(parts) -> text. Whatever has no form of its own is written as json("..."), so nothing is lost.

# Control characters, which a text can hold only as a number, such as \007.
const CONTROL := "\u0001\u0002\u0003\u0004\u0005\u0006\u0007\u0008\u0009\u000a\u000b\u000c\u000d\u000e\u000f\u0010\u0011\u0012\u0013\u0014\u0015\u0016\u0017\u0018\u0019\u001a\u001b\u001c\u001d\u001e\u001f\u007f"
const RESERVED := ["and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if", "in", "local", "nil", "not",
	"or", "repeat", "return", "then", "true", "until", "while"]
const OWN := ["event", "event_json", "own_step_json", "value", "value_json", "json", "all", "any", "number", "switch", "word", "math", "ipairs", "on", "_", "it", "seen", "seen_at"]
# Words of the format that Lua keeps for itself, and one that already means something else here.
const STEP_NAMES := {"end": "end_battle", "event": "switch_event"}
const FIELD_NAMES := {"for": "seconds", "repeat": "again", "do": "action"}
# What the function of an event gets: run = function(e) ... e.who
const CAUSE := {"who": "it", "seen": "seen", "seen_at": "seen_at"}
const COUNTED := ["men", "vehicles", "notices", "players"]
const IN_SUMS := COUNTED + ["men_at_start", "vehicles_at_start", "men_lost", "vehicles_lost"]      # these have no condition of their own
const MATH := {"min": 2, "max": 2, "floor": 1, "abs": 1, "random": 2}
const COMPARE := ["==", "~=", "<", "<=", ">", ">="]
const POWER := {"or": 1, "and": 2, "==": 3, "~=": 3, "<": 3, "<=": 3, ">": 3, ">=": 3, "+": 5, "-": 5, "*": 6, "/": 6, "%": 6}
const NOT_HERE := {
	"goto": "There is no goto. Use if, while or another event.",
	"repeat": "There is no repeat ... until. Use: while not (...) do ... end",
}
# What other languages write instead. Whoever knows one of them slips now and then.
const ELSEWHERE := {
	"!=": "\"Not the same\" is written ~=.", "!": "\"Not\" is written as a word: not dead(\"orlov\").",
	"&": "\"And\" is written as a word: dead(\"orlov\") and waves > 2.", "|": "\"Or\" is written as a word: dead(\"orlov\") or waves > 2.",
	"“": "Quotes have to be straight ones: \".", "”": "Quotes have to be straight ones: \".", "„": "Quotes have to be straight ones: \".", "‘": "Quotes have to be straight ones: \".", "’": "Quotes have to be straight ones: \".",
}
const ABOVE := ["name", "folder"]      # what an own step can have, too: ---@name and ---@folder above it
const DEEP := 60
const CHAIN := 150          # parts of 1 + 1 + 1 ..., and how deep an entry may be to be written as a script
const MISTAKES := 100       # then the reader stops
const MOST_LETTERS := 1000000
const MOST_WORDS := 200000   # words and signs, about 14,000 lines. Each costs far more time than a letter
const WIDE := 110

var words := {}             # words.json

var _t := []                # tokens: {"k", "v", "line", "c"}
var _i := 0
var _found := []
var _lines := {}
var _values := {}
var _functions := {}        # name -> its blanks, in order
var _names := []            # blanks, counters and results that can be used here
var _cause := ""            # what the event's function calls what set it off, usually e
var _run := ""              # where the steps of the event being read belong
var _loose := []            # comments met inside a statement
var _bad := false           # the statement being read has a mistake
var _open_block := {}       # the first block whose "end" stands further left than it should: {"line", "word", "fix"}
var _deep := 0
var _line_starts := {}      # line -> its first token
var _token := RegEx.create_from_string("[A-Za-z_][A-Za-z0-9_]*|\\d+\\.\\d+(?:[eE][+-]?\\d+)?|\\d+(?:[eE][+-]?\\d+)?|==|~=|<=|>=|\\.\\.\\.?|[-+*/%#^<>=(){}\\[\\];:,.]")


func setup(the_words: Dictionary) -> void:
	words = the_words
	know({})


## The values and own steps of the rest of the mission, for a script that holds only a part of it, such as one event.
func know(mission: Dictionary, remembered := []) -> void:
	_known_values = remembered + ["difficulty"]
	_known_functions = {}
	_known_types = {}
	for n in words.get("ready", {}).get("own_steps", {}):
		_known_functions[n] = words.ready.own_steps[n].blanks.keys()
		_known_types[n] = words.ready.own_steps[n].blanks
	if mission.get("values") is Dictionary:
		_known_values += mission["values"].keys()
	for n in mission.get("own_steps") if mission.get("own_steps") is Dictionary else {}:
		var own = mission.own_steps[n]
		if _good_name(n) and own is Dictionary and own.get("blanks", {}) is Dictionary:
			_known_functions[n] = own.get("blanks", {}).keys()
			_known_types[n] = own.get("blanks", {})


var _known_values := []
var _known_functions := {}
var _known_types := {}       # what goes into each blank: {own step: {blank: kind}}
var _types := {}             # the same, with the own steps of this script


# === Reading ====================================================================================

func read(text: String) -> Dictionary:
	_found = []
	_lines = {}
	_values = {}
	_loose = []
	_names = []
	_params_wanted = []
	_uses = []
	_deep = 0
	_bad = false
	_open_block = {}
	var out := {"events": {}, "own_steps": {}, "values": _values, "lines": _lines, "found": _found}
	if text.length() > MOST_LETTERS:
		_say(1, "This script is too long.", "")
		return out
	if not _split(text):
		return out
	_look_ahead()
	_i = 0
	var last = null
	while _now().k != "eof" and _found.size() < MISTAKES:
		_bad = false
		_loose = []
		_names = []
		_deep = 0
		_open_block = {}
		var from := _i
		var note := []
		for c in _now().c:
			if not c.own and last is Dictionary:
				_add_note(last, [c.v])
			else:
				if not note.is_empty() and c.gap:
					note.append("")
				note.append(c.v)
		_now().c = []
		var entry = _top(out)
		if _bad:
			_to_next_top(from)
			last = null
			continue
		_take_op(";")
		if entry is Dictionary:
			note.append_array(_loose)
			_add_note(entry, note)
			last = entry
	if _found.size() >= MISTAKES:
		return out
	if last is Dictionary:
		_add_note(last, _now().c.map(func(c): return c.v))
	_find_types(out.own_steps)
	if not last is Dictionary and not _now().c.is_empty() and _found.is_empty():
		_say(_now().c[0].line, "A comment with nothing below it would be lost.", "Put it above an event.")
	return out


func _say(line: int, text: String, fix: String, at := -1, to := -1) -> void:
	if _found.size() < MISTAKES:
		_found.append({"level": "error", "line": line, "text": text.left(400), "fix": fix.left(400), "at": at, "to": to})


# The first mistake of a statement counts; what follows from it only confuses.
func _wrong(text: String, fix := "", line := 0):
	if not _bad:
		var here := _i
		if line > 0:              # the word that the complaint names, if it stands on that line
			here = _line_starts.get(line, _i)
			for i in range(here + 1, mini(here + 1000, _t.size())):
				if _t[i].line != line:
					break
				if ( _t[here].k != "eof" and not text.contains(str(_t[here].v)) and text.contains(str(_t[i].v)) and _t[i].k != "op"):
					here = i
		_say(_t[here].line, text, fix, _t[here].at, _t[here].to)
	_bad = true
	return null


func _split(text: String) -> bool:
	_t = []
	var at := 0
	var line := 1
	var comments := []
	var line_from := 0          # where this line begins
	var last_line := 0          # where the last token or comment ended
	var fresh := true           # nothing but room on this line so far
	while at < text.length():
		var c := text[at]
		if c == "\n":
			line += 1
			at += 1
			line_from = at
			fresh = true
			continue
		if c in " \t\r":
			at += 1
			continue
		if text.substr(at, 2) == "--":
			var long_one := text.substr(at + 2, 2) == "[["
			var end := text.find("]]" if long_one else "\n", at)
			if end < 0:
				if long_one:
					_say(line, "This comment has no end.", "Close it with ]].")
					return false
				end = text.length()
			var words_in := text.substr(at + (4 if long_one else 2), end - at - (4 if long_one else 2)).trim_suffix("\r")
			comments.append({"v": words_in.trim_prefix("-").trim_prefix(" ") if not long_one else words_in.strip_edges(), "line": line,
				"own": fresh, "gap": line > last_line + 1})
			line += words_in.count("\n")
			last_line = line
			at = end + (2 if long_one else 0)
			continue
		var tok := {"k": "", "v": null, "line": line, "c": comments, "gap": line > last_line + 1, "first": fresh, "at": at, "to": at, "col": at - line_from}
		if c == "\"" or c == "'":
			var got := _string(text, at, line)
			if got.is_empty():
				return false
			tok.k = "text"
			tok.v = got[0]
			at = got[1]
		elif text.substr(at, 2) == "[[":
			var end := text.find("]]", at)
			if end < 0:
				_say(line, "This text has no end.", "Close it with ]].")
				return false
			tok.k = "text"
			tok.v = text.substr(at + 2, end - at - 2).trim_prefix("\n")
			line += text.substr(at, end - at).count("\n")
			at = end + 2
		else:
			var m := _token.search(text, at)
			if m == null or m.get_start() != at:
				var slip := "!=" if text.substr(at, 2) == "!=" else c
				_say(line, "The character %s has no meaning here." % slip, ELSEWHERE.get(slip, "Text goes in quotes."), at, at + slip.length())
				return false
			var v := m.get_string()
			at = m.get_end()
			if v[0] in "0123456789":
				tok.k = "number"
				tok.v = v.to_float() if v.contains(".") or v.contains("e") or v.contains("E") else (v.to_int() if v.length() < 18 else v.to_float())
				if not is_finite(tok.v):
					_say(line, "This number is too large.", "The largest that makes sense here is a thousand million.", tok.at, at)
					return false
			else:
				tok.k = "name" if v[0] == "_" or v[0].to_lower() != v[0].to_upper() else "op"
				tok.v = v
		tok.to = at
		comments = []
		fresh = false
		last_line = line
		_t.append(tok)
		if _t.size() > MOST_WORDS:
			_say(line, "This script is too long.", "At most %d words and signs can be read at once. Read it in parts." % MOST_WORDS)
			return false
	_t.append({"k": "eof", "v": "", "line": line, "c": comments, "gap": true, "first": true, "at": at, "to": at, "col": 0})
	return true


# Pieces are joined at the end: adding letter by letter to a long text takes ever longer.
func _string(text: String, at: int, line: int) -> Array:
	var quote := text[at]
	var out := PackedStringArray()
	var i := at + 1
	var from := i               # where the piece begins that is taken as it is
	while i < text.length():
		var c := text[i]
		if c == quote:
			out.append(text.substr(from, i - from))
			return ["".join(out), i + 1]
		if c == "\n":
			break
		if c != "\\":
			i += 1
			continue
		out.append(text.substr(from, i - from))
		var e := text.substr(i + 1, 1)
		i += 2
		match e:
			"n": out.append("\n")
			"t": out.append("\t")
			"r": out.append("\r")
			"\\", "\"", "'": out.append(e)
			_:
				if e.is_valid_int():
					var digits := e
					while digits.length() < 3 and text.substr(i, 1).is_valid_int():
						digits += text[i]
						i += 1
					var which := maxi(1, digits.to_int())
					if which > 31 and which != 127:
						_say(line, "\\%s isn't needed in a text." % digits, "Write the letter or sign itself.")
						return []
					out.append(CONTROL[which - 1 if which < 32 else -1])
				else:
					_say(line, "\\%s has no meaning in a text." % e, "For a backslash write \\\\.")
					return []
		from = i
	_say(line, "This text has no end.", "Close it with %s on the same line." % quote)
	return []


# Names of values and own steps may be used before they are declared.
func _look_ahead() -> void:
	_line_starts = {}
	for i in range(_t.size() - 1, -1, -1):
		_line_starts[_t[i].line] = i
	_values_known = {}
	_functions = _known_functions.duplicate(true)
	for n in _known_values:
		_values_known[n] = true
	var depth := 0
	for i in _t.size() - 1:
		var t: Dictionary = _t[i]
		if t.k == "name" and t.v in ["function", "if", "for", "while"]:
			if t.v == "function" and depth == 0 and _t[i + 1].k == "name" and _t[i + 1].v not in RESERVED:
				_functions[_t[i + 1].v] = []
				for j in range(i + 3, _t.size()):
					if _t[j].k == "name" and _t[j].v not in RESERVED:
						_functions[_t[i + 1].v].append(_t[j].v)
					elif not (_t[j].k == "op" and _t[j].v == ","):
						break
			depth += 1
		elif t.k == "name" and t.v == "end":
			depth = maxi(0, depth - 1)
		elif depth == 0 and t.k == "name" and t.v == "own_step_json" and i + 4 < _t.size() and _t[i + 2].k == "text" and _good_name(_t[i + 2].v):
			var step = _from_json(_t[i + 4])
			if step.size() == 1 and step[0] is Dictionary and step[0].get("blanks", {}) is Dictionary:
				_functions[_t[i + 2].v] = step[0].get("blanks", {}).keys()
		elif depth == 0 and t.k == "name" and t.first and t.v not in RESERVED and _t[i + 1].k == "op" and _t[i + 1].v == "=":
			_values_known[t.v] = true
		elif depth == 0 and t.k == "name" and t.v == "local" and _t[i + 1].k == "name":
			_values_known[_t[i + 1].v] = true
		elif depth == 0 and t.k == "name" and t.v in ["value", "value_json"] and i + 2 < _t.size() and _t[i + 2].k == "text":
			_values_known[_t[i + 2].v] = true


var _values_known := {}


func _to_next_top(from: int) -> void:
	_i = maxi(_i, from + 1)
	while _now().k != "eof" and not (_now().first and _now().k == "name" and _now().v in ["event", "function", "event_json", "own_step_json", "value_json"]):
		_i += 1


func _now() -> Dictionary:
	return _t[_i]


func _next() -> Dictionary:
	var t: Dictionary = _t[_i]
	for c in t.c:
		_loose.append(c.v)
	t.c = []
	if t.k != "eof":
		_i += 1
	return t


func _is_op(v: String) -> bool:
	return _now().k == "op" and _now().v == v


func _is_word(v: String) -> bool:
	return _now().k == "name" and _now().v == v


func _take_op(v: String) -> bool:
	if _is_op(v):
		_next()
		return true
	return false


func _need_op(v: String, fix := "") -> bool:
	if _take_op(v):
		return true
	if _is_word("end") and v != ")":
		_wrong("There is one \"end\" too many.", "Only function, if, for and while have one.")
		return false
	if _is_op("=") and fix == "":
		fix = "To compare two things, write ==."
	_wrong("Here should be \"%s\", not %s." % [v, _seen()], fix if fix != "" or v != ")" else "A bracket was left open before this.")
	return false


func _need_word(v: String, fix := "") -> bool:
	if _is_word(v):
		_next()
		return true
	if _is_op("=") and fix == "":
		fix = "To compare two things, write ==."
	_wrong("Here should be \"%s\", not %s." % [v, _seen()], fix)
	return false


# The "end" of the block that began at token `from`. One that stands further left belongs to a block around it, so the end
# of this one was forgotten. That shows only later, when there is none left for the outermost.
func _need_end(from: int, fix := "", else_if := false) -> bool:
	var begin: Dictionary = _t[_line_starts.get(_t[from].line, from)]
	if _open_block.is_empty() and _is_word("end") and _now().first and _now().col < begin.col:
		_open_block = {"line": _t[from].line, "word": _t[from].v,
			"fix": "An \"if\" after \"else\" is a new one with an end of its own. Write elseif, as one word, to go on with the first." if else_if else ""}
	return _need_word("end", fix)


func _no_end():
	if _open_block.is_empty():
		return _wrong("There is an \"end\" missing before this.", "function, if, for and while each need their own end.")
	return _wrong("There is an \"end\" missing for this \"%s\"." % _open_block.word, _open_block.fix if _open_block.fix != "" else "function, if, for and while each need their own end.", _open_block.line)


func _seen() -> String:
	return "the end of the script" if _now().k == "eof" else "\"%s\"" % str(_now().v).left(40)


func _add_note(entry: Dictionary, some: Array) -> void:
	if some.is_empty():
		return
	var text := "\n".join(some)
	entry["note"] = text if not entry.get("note") is String else entry.note + "\n" + text


# --- The outermost level

func _top(out: Dictionary):
	var line: int = _now().line
	if _is_word("local"):
		_next()
	if _is_word("function"):
		return _function(out, line)
	if _now().k == "name" and _now().v not in RESERVED:
		var ahead: Dictionary = _t[_i + 1]
		if ahead.k == "op" and ahead.v == "=":
			return _declare(line)
		if ahead.k == "op" and ahead.v == "(":
			match _now().v:
				"event", "on": return _event(out, line)
				"event_json": return _in_json(out.events, "events.", line)
				"own_step_json": return _in_json(out.own_steps, "own_steps.", line)
				"value_json": return _in_json(_values, "values.", line)
				"value": return _value_entry(line)
	if _is_word("end"):
		return _wrong("There is one \"end\" too many.", "Only function, if, for and while have one.")
	return _wrong("Only events, own steps and values can stand here, not %s." % _seen(),
		"Steps belong into an event: event(\"name\", { when = ..., run = function(e) ... end })", line)


func _event(out: Dictionary, line: int):
	_next()
	_next()
	if _now().k != "text":
		return _wrong("An event begins with its name in quotes.", "event(\"ambush\", { when = notices(\"lookout\", \"west\"), run = function(e) ... end })")
	var n: String = _next().v
	if out.events.has(n):
		return _wrong("There are two events called \"%s\"." % n, "Give one another name.", line)
	if not _need_op(",", "After the name comes { when = ..., run = function(e) ... end }."):
		return null
	if not _is_op("{"):
		return _wrong("After the name comes { when = ..., run = function(e) ... end }.", "")
	var e := {}
	_lines["events." + n] = line
	_run = "events.%s.do" % n
	var fields := _expression()
	_run = ""
	if _bad:
		return null
	if not fields.list.is_empty():
		return _wrong("Every entry here needs a name.", "Write when = in front of the condition.", line)
	var no_when := false
	for f in fields.map:
		var key := _field(f[0])
		if key == "run":
			if f[1].k != "steps":
				return _wrong("run has to be function(e) ... end.", "", line)
			e["do"] = f[1].list
			_add_note(e, f[1].note)
		elif key == "when":
			if f[1].k == "nil":         # it hasn't got one yet. The checker says so
				no_when = true
			else:
				e["when"] = _condition(f[1])
		elif key == "stays_true":
			e[key] = _time_of(_data(f[1]))
		elif key == "repeat":
			var r = _data(f[1])
			if r is Dictionary and r.has("rest"):
				r["rest"] = _time_of(r.rest)
			e[key] = r
		else:
			e[key] = _data(f[1])
		if _bad:
			return null
	if not e.has("when") and not no_when or not e.has("do"):
		return _wrong("An event needs both when = and run =.", "", line)
	if not _need_op(")", "An event ends with })."):
		return null
	out.events[n] = e
	return e


# run = function(e) ... end
func _steps_of_event() -> Dictionary:
	var from := _i
	_next()
	if _need_op("("):
		if _now().k == "name" and not _now().v in RESERVED:
			_cause = _next().v
		_need_op(")", "The function of an event takes one thing, e.")
	_names = ["it", "seen", "seen_at"]
	var beside := {}
	var where := _run
	_run = ""
	var list := _block(where, beside)
	if not _bad:
		_need_end(from)
	_names = []
	_cause = ""
	return {"k": "steps", "list": list, "note": [beside.note] if beside.has("note") else []}


# [what is in such a text], or [] if it can't be read. JSON.parse_string would put every mistake into the game's log.
static func _from_json(e: Dictionary) -> Array:
	var json := JSON.new()
	return [json.data] if e.k == "text" and json.parse(e.v) == OK else []


# An event, own step or value that has no form in the script.
func _in_json(into: Dictionary, path: String, line: int):
	_next()
	var args := _arguments()
	if _bad:
		return null
	var data := _from_json(args[1]) if args.size() == 2 and args[0].k == "text" else []
	if data.is_empty():
		return _wrong("This has to be a name and an entry in JSON.", "", line)
	if into.has(args[0].v):
		return _wrong("\"%s\" is there twice." % args[0].v, "Give one another name.", line)
	_lines[path + args[0].v] = line
	into[args[0].v] = data[0]
	return data[0]


func _function(out: Dictionary, line: int):
	var from := _i
	_next()
	if _now().k != "name" or _now().v in RESERVED:
		return _wrong("An own step needs a name.", "function fall_back(who, to) ... end")
	var n: String = _next().v
	if _word_of("steps", n) != "" or _word_of("conditions", n) != "" or n in OWN:
		return _wrong("\"%s\" is a word of the Box already." % n, "Give your own step another name.", line)
	if out.own_steps.has(n):
		return _wrong("There are two own steps called \"%s\"." % n, "Give one another name.", line)
	if not _need_op("("):
		return null
	var blanks := {}
	while not _is_op(")"):
		if _now().k != "name" or _now().v in RESERVED:
			return _wrong("Here should be the name of a blank, not %s." % _seen(), "")
		blanks[_next().v] = ""
		if not _is_op(")") and not _need_op(","):
			return null
	_next()
	_names = blanks.keys()
	var step := {"blanks": blanks}
	_lines["own_steps." + n] = line
	step["do"] = _block("own_steps.%s.do" % n, step)
	if _bad or not _need_end(from):
		return null
	out.own_steps[n] = step
	_params_wanted.append([step, n, line])
	return step


var _params_wanted := []
var _uses := []              # calls of own steps. What their blanks take may stand further down


# What goes into the blanks of own steps, and then every number in a blank for a time becomes a time.
func _find_types(own: Dictionary) -> void:
	_types = _known_types.duplicate()
	for n in own:
		_types[n] = own[n].get("blanks", {}) if own[n] is Dictionary else {}
	for wanted in _params_wanted:
		_read_params(wanted[0])
	# A blank can go on into another own step, so what is found for one may tell the next.
	for _again in _params_wanted.size():
		var more := false
		for wanted in _params_wanted:
			for b in wanted[0].blanks:
				if wanted[0].blanks[b] == "":
					wanted[0].blanks[b] = _type_from_use(wanted[0]["do"], b)
					more = more or wanted[0].blanks[b] != ""
		if not more:
			break
	for wanted in _params_wanted:
		for b in wanted[0].blanks:
			if wanted[0].blanks[b] == "":
				_say(wanted[2], "What goes into the blank \"%s\" of \"%s\" isn't clear." % [b, wanted[1]], "Write above the function: ---@param %s group (or place, person, number, text, ...)" % b)
	for step in _uses:
		var types = _types.get(step.use)
		for b in types if types is Dictionary else {}:
			if step.has(b) and types[b] is String and types[b] == "time":
				step[b] = _time_of(step[b])


# What stands above an own step, besides its note: "---@name Falls back" and "---@folder What they do", and "---@param who group"
# for what a blank takes. Left out, that is found from where the blank is used.
func _read_params(step: Dictionary) -> void:
	var rest := []
	for l in str(step.get("note", "")).split("\n"):
		var w: PackedStringArray = l.strip_edges().split(" ", false)
		if w.size() == 3 and w[0] == "@param" and step.blanks.has(w[1]):
			step.blanks[w[1]] = w[2]
		elif w.size() > 1 and w[0].trim_prefix("@") in ABOVE and w[0][0] == "@" and not step.has(w[0].substr(1)):
			step[w[0].substr(1)] = l.strip_edges().trim_prefix(w[0]).strip_edges()
		else:
			rest.append(l)
	if "\n".join(rest) == "":
		step.erase("note")
	else:
		step["note"] = "\n".join(rest)


# Where a group or a side can stand, a blank is a group, unless its maker says otherwise.
static func _one_kind(kind: String) -> String:
	return "group" if kind == "group_or_side" else kind


func _type_from_use(list: Array, blank: String) -> String:
	for x in list:
		if not x is Dictionary:
			continue
		var called = _types.get(x.use) if x.get("use") is String else null
		for b in called if called is Dictionary else {}:
			if x.get(b) is String and x[b] == "$" + blank and str(called[b]) != "":
				return str(called[b])
		for part in ["conditions", "steps"]:
			for w in words.get(part, {}):
				if not x.has(w):
					continue
				var about: Dictionary = words[part][w]
				var fields: Dictionary = about.get("with", {}).merged(about.get("may", {}))
				if x[w] is String and x[w] == "$" + blank:
					return _one_kind(str(about.takes))
				for f in fields:
					if x.get(f) is String and x[f] == "$" + blank:
						return _one_kind(str(fields[f]))
		for v in x.values():
			var inner: Array = v if v is Array else ([v] if v is Dictionary else [])
			var got := _type_from_use(inner, blank)
			if got != "":
				return got
			if v is String and v.begins_with("=") and RegEx.create_from_string("\\b%s\\b" % blank).search(v) != null:
				return "number"
	return ""


func _declare(line: int):
	var n: String = _next().v
	_next()
	var from := _expression()
	if _bad:
		return null
	if n in _values:
		return _wrong("There are two values called \"%s\"." % n, "Outside of events, = declares a value, and that once.", line)
	if _word_of("conditions", n) != "" or _word_of("steps", n) != "" or n in OWN:
		return _wrong("\"%s\" is a word of the Box already." % n, "Give the value another name.", line)
	var v := {}
	if from.k == "call" and from.f in ["number", "switch", "word"]:
		v["type"] = from.f
		for i in from.args.size():
			var a = _data(from.args[i])
			if a is Dictionary and i == from.args.size() - 1:
				v.merge(a)
			elif i == 0:
				v["start"] = a
			else:
				return _wrong("%s takes the starting value and { ... }." % from.f, "waves = number(0, { least = 0, most = 5 })", line)
	else:
		var a = _data(from)
		if a is String and not from.k == "text" or a is Array or a is Dictionary:
			return _wrong("A value begins as a number, true, false or a word.", "waves = 0", line)
		v = {"type": "switch" if a is bool else ("word" if a is String else "number"), "start": a}
	if _bad:
		return null
	_values[n] = v
	_lines["values." + n] = line
	return v


func _value_entry(line: int):
	_next()
	var args := _arguments()
	if _bad:
		return null
	var v = _data(args[1]) if args.size() == 2 and args[0].k == "text" else null
	if not v is Dictionary:
		return _wrong("This has to be a name and { type = ... }.", "", line)
	_values[args[0].v] = v
	_lines["values." + args[0].v] = line
	return v


# --- Steps

func _block(path: String, parent: Dictionary) -> Array:
	var list := []
	var before_it := _names.duplicate()      # what is noted inside is gone afterwards
	_deep += 1
	if _deep > DEEP:
		_wrong("This is nested too deeply.")
	while not _bad:
		# Comments: beside a step, right above one, or standing alone.
		var note := []
		for c in _now().c:
			if not c.own:
				_add_note(list[-1] if not list.is_empty() else parent, [c.v])
				continue
			if c.gap and not note.is_empty():
				list.append({"note": "\n".join(note)})
				note = []
			note.append(c.v)
		var alone: bool = _now().gap or _now().k == "eof" or (_now().k == "name" and _now().v in ["end", "else", "elseif"])
		_now().c = []
		if alone and not note.is_empty():
			list.append({"note": "\n".join(note)})
			note = []
		if _now().k == "eof" and not _open_block.is_empty():
			_no_end()
			break
		if _now().k == "eof":
			_wrong("The script ends in the middle of this.", "There is an \"end\" missing.", _lines.get(path.trim_suffix(".do"), 0))
			break
		if _now().k == "name" and _now().v in ["end", "else", "elseif"]:
			break
		if _take_op(";"):
			continue
		var before := _loose
		_loose = []
		_lines["%s.%d" % [path, list.size()]] = _now().line
		var step = _statement("%s.%d" % [path, list.size()])
		if _bad:
			break
		if step is Dictionary:
			_add_note(step, note + _loose)
			list.append(step)
		_loose = before
	_deep -= 1
	_names = before_it
	return list


func _statement(path: String):
	var line: int = _now().line
	var began := _i
	if _is_op("}") or _is_op(")") or _is_op(","):
		return _no_end()
	if _is_op("/") and _t[_i + 1].k == "op" and _t[_i + 1].v == "/":
		return _wrong("A comment begins with --, not with //.", "-- like this")
	if _now().k != "name":
		return _wrong("A step begins with a word, not with %s." % _seen(), "")
	var w: String = _now().v
	# At the very left something new begins, so the block before it was never closed.
	if w in ["event", "function"] and _now().first and _now().col == 0 and not _open_block.is_empty():
		return _no_end()
	if NOT_HERE.has(w):
		return _wrong(NOT_HERE[w])
	match w:
		"if", "elseif":
			_next()
			var step := {"if": _condition(_expression())}
			if _bad or not _need_word("then"):
				return null
			if step["if"] == {"any": []}:
				step = {}
				step["aside"] = _block(path + ".aside", step)
				_need_end(began, "What stands in \"if false then\" is set aside. It has no else.")
				return step
			step["then"] = _block(path + ".then", step)
			if _is_word("elseif"):
				_lines[path + ".else.0"] = _now().line
				_deep += 1
				var inner = _statement(path + ".else.0") if _deep <= DEEP else _wrong("This is nested too deeply.")
				_deep -= 1
				step["else"] = [inner]
				return step
			var else_if := false
			if _is_word("else"):
				_next()
				else_if = _is_word("if") and not _now().first
				step["else"] = _block(path + ".else", step)
			_need_end(began, "", else_if)
			return step
		"while":
			_next()
			var step := {"while": _condition(_expression())}
			if _bad or not _need_word("do"):
				return null
			step["do"] = _block(path + ".do", step)
			_need_end(began)
			return step
		"for":
			return _for(path)
		"return":
			_next()
			if not (_now().k == "name" and _now().v in ["end", "else", "elseif"]):
				return _wrong("return stands alone, as the last step.", "Own steps can't give anything back. Set a value instead.")
			return {"return": true}
		"break":
			_next()
			return {"break": true}
		"local":
			_next()
			var n = _next().v
			if not n is String or not _ident(n) or not _need_op("="):
				return _wrong("Here should be: local name = step(...)", "", line)
			var from := _expression()
			if _bad:
				return null
			if n in _names:
				return _wrong("\"%s\" is there already." % n, "Take another name.", line)
			var kept = {"let": n, "to": null}
			if from.k == "call" and _word_of("steps", from.f) != "":
				if not words.steps[_word_of("steps", from.f)].has("gives"):
					return _wrong("%s gives nothing back." % from.f, "Write it without \"local %s =\"." % n, line)
				kept = _call(from, "steps")
				if kept is Dictionary:
					kept["as"] = n
			else:
				kept.to = _data(from)
			if _bad:
				return null
			_names.append(n)
			return kept
		"function":
			return _wrong("Own steps stand outside of events.", "")
	if w in RESERVED:
		return _wrong("\"%s\" can't stand here." % w, "")
	var ahead: Dictionary = _t[_i + 1]
	if ahead.k == "op" and ahead.v == "=":
		return _assign(line)
	if ahead.k == "op" and ahead.v in ["+", "-", "*", "/"] and _t[_i + 2].k == "op" and _t[_i + 2].v in ["=", ahead.v]:
		return _wrong("%s%s has no meaning here." % [ahead.v, _t[_i + 2].v], "Write it out: %s = %s %s %s" % [w, w, ahead.v, "1" if _t[_i + 2].v != "=" else "..."], line)
	var e := _expression()
	if _bad:
		return null
	if e.k != "call":
		return _wrong("This does nothing.", "A step is written like send(\"column\").", line)
	return _call(e, "steps")


func _for(path: String):
	var begin := _i
	_next()
	var line: int = _now().line
	if _now().k != "name" or _now().v in RESERVED:
		return _wrong("Here should be a name.", "for i = 1, 3 do ... end")
	var n: String = _next().v
	var step := {}
	if _take_op("="):
		var from := _expression()
		if _bad or not _need_op(","):
			return null
		if from.k != "number" or from.v != 1:
			return _wrong("Counting begins at 1.", "for i = 1, 3 do ... end", line)
		step = {"repeat": [], "times": _data(_expression())}
		if _bad:
			return null
		if not step.times is int and not step.times is float and not step.times is String:
			return _wrong("How often has to be a number.", "for i = 1, 3 do ... end", line)
		if n != "_":
			step["as"] = n
	elif _is_op(",") or _is_word("in"):
		if _take_op(","):
			if _now().k != "name":
				return _wrong("Here should be a name.", "for _, g in ipairs({ \"one\", \"two\" }) do ... end")
			n = _next().v
		if not _need_word("in"):
			return null
		var from := _expression()
		if _bad:
			return null
		if from.k == "call" and from.f in ["ipairs", "pairs"] and from.args.size() == 1:
			from = from.args[0]
		var list = {"of": _data(from.args[0])} if from.k == "call" and from.f == "groups_of" and from.args.size() == 1 else ({"list": _data(from.args[0])} if from.k == "call" and from.f == "groups_in" and from.args.size() == 1 else _data(from))
		if _bad:
			return null
		if not list is Array and not list is Dictionary:
			return _wrong("Going through things needs a list of names.", "for _, g in ipairs({ \"one\", \"two\" }) do ... end", line)
		step = {"each": list, "as": n}
	else:
		return _wrong("A for is written in one of two ways.", "for i = 1, 3 do ... end, or: for _, g in ipairs({ \"one\", \"two\" }) do ... end")
	if step.has("repeat") and _is_op(","):
		return _wrong("Counting always goes up by 1.", "for i = 1, 3 do ... end")
	if not _need_word("do"):
		return null
	var before := _names.duplicate()
	if n != "_":
		_names.append(n)
	var inside := "repeat" if step.has("repeat") else "do"
	step[inside] = _block(path + "." + inside, step)
	_names = before
	_need_end(begin)
	return step


func _assign(line: int):
	var n: String = _next().v
	_next()
	var e := _expression()
	if _bad:
		return null
	if n in _names:
		return _wrong("\"%s\" can't be changed after it was made." % n, "Use a value, declared at the top.", line)
	if not _values_known.has(n):
		return _wrong("There is no value called \"%s\"." % n, "Declare it at the top of the script, outside of events: %s = 0" % n, line)
	if e.k == "two" and e.op in ["+", "-"] and e.l.k == "name" and e.l.v == n and not e.l.has("p"):
		var by = _data(e.r)
		if by is int or by is float:
			return {"add": n, "by": by if e.op == "+" else -by}
		if by is String and e.op == "+":
			return {"add": n, "by": by}
	return {"set": n, "to": _data(e)}


# --- Words

## The word of the format that this name stands for in `part`, or "".
func _word_of(part: String, n: String) -> String:
	if part == "steps":
		for w in STEP_NAMES:
			if STEP_NAMES[w] == n:
				return w
		if STEP_NAMES.has(n):
			return ""
	return n if words.get(part, {}).has(n) else ""


static func _field(n: String) -> String:
	for f in FIELD_NAMES:
		if FIELD_NAMES[f] == n:
			return f
	return n


func _call(e: Dictionary, part: String):
	var n: String = e.f
	if n == "json":
		var data = (_from_json(e.args[0]) + [null])[0] if e.args.size() == 1 else null
		if not data is Dictionary:
			data = null
		return data if data != null else _wrong("This isn't an entry in JSON.", "", e.line)
	if part == "steps" and _functions.has(n):
		var step := {"use": n}
		_uses.append(step)
		return _fill(e, step, _functions[n], {})
	var w := _word_of(part, n)
	if w == "" and STEP_NAMES.has(n) and part == "steps":
		return _wrong("Here \"%s\" is called %s." % [n, STEP_NAMES[n]], "", e.line)
	if w == "":
		var other := _word_of("conditions" if part == "steps" else "steps", n)
		if other != "":
			return _wrong("%s is %s." % [n, "a condition, not a step" if part == "steps" else "a step, not a condition"],
				"Conditions stand in when, if, while and wait_until." if part == "steps" else "Steps stand between function() and end.", e.line)
		if n.begins_with("math.") or n in ["print", "require", "pcall", "string", "table"]:
			return _wrong("%s doesn't exist here. This is a small part of Lua." % n, "", e.line)
		var near := _nearest(n, part)
		return _wrong("There is no %s called \"%s\"." % ["step" if part == "steps" else "condition", n],
			"Did you mean %s?" % near if near != "" else "The words are in words.md. An own step stands outside of events: function %s() ... end" % n if part == "steps" else "The words are in words.md.", e.line)
	var about: Dictionary = words[part][w]
	var step := {w: null}
	var fields: Array = about.get("with", {}).keys()
	fields += _first_may(w, about)
	return _fill(e, step, fields, about, w)


# What stands in the brackets of a call: the thing itself, what is needed in the order of the word list, and { more }.
func _fill(e: Dictionary, step: Dictionary, needed: Array, about: Dictionary, w := ""):
	var args: Array = e.args.duplicate()
	var types: Dictionary = about.get("with", {}).merged(about.get("may", {}))
	var more = null
	if not args.is_empty() and args[-1].k == "table" and args[-1].list.is_empty() and not (w != "" and args.size() == 1 and about.get("takes") == null):
		more = args.pop_back()
	if w != "":
		var takes: String = str(about.get("takes", ""))
		if args.is_empty():
			return _wrong("%s needs something in its brackets." % e.f, _how(w, about), e.line)
		var first: Dictionary = args.pop_front()
		if takes == "condition":
			step[w] = _condition(first)
		else:
			step[w] = _data(first)
			if takes == "time":
				step[w] = _time_of(step[w])
	if args.size() > needed.size():
		return _wrong("%s takes %s." % [e.f, "at most %d in its brackets, and then { ... }" % (needed.size() + (1 if w != "" else 0))], _how(w, about), e.line)
	for i in args.size():
		var key: String = needed[i]
		step[key] = _data(args[i])
		if types.get(key) == "time":
			step[key] = _time_of(step[key])
	if more != null:
		for f in more.map:
			var key := _field(f[0])
			if step.has(key):
				return _wrong("%s is there twice." % f[0], _how(w, about), e.line)
			step[key] = _data(f[1])
			if types.get(key) == "time":
				step[key] = _time_of(step[key])
	return null if _bad else step


func _how(w: String, about: Dictionary) -> String:
	if not about.has("example"):
		return ""
	var part := "steps" if words.get("steps", {}).get(w) == about else "conditions"
	return "Write it like this: " + (_line_of(about.example) if part == "steps" else _condition_text(about.example))


# The first of the things that may be left out can stand without its name, too: order("column", "attack", "bridge").
func _first_may(w: String, about: Dictionary) -> Array:
	return [] if w in ["men", "vehicles", "players", "value"] else about.get("may", {}).keys().slice(0, 1)


# One letter too many, missing or wrong, or two that changed places.
static func _one_slip(a: String, b: String) -> bool:
	if a.length() < 3 or absi(a.length() - b.length()) > 1:
		return false
	var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]:
		i += 1
	return a.substr(i + 1) == b.substr(i + 1) or a.substr(i) == b.substr(i + 1) or a.substr(i + 1) == b.substr(i) \
		or (a.substr(i, 2) == b.substr(i, 2).reverse() and a.substr(i + 2) == b.substr(i + 2))


func _nearest(n: String, part: String) -> String:
	var best := ""
	var most := 0.6
	for w in words.get(part, {}).keys() + (_functions.keys() if part == "steps" else []):
		var name: String = STEP_NAMES.get(w, w) if part == "steps" else w
		var like := maxf(name.similarity(n), 0.7 if _one_slip(name, n) else 0.0)
		if like > most:
			most = like
			best = name
	return best


static func _time_of(v):
	if v is int or v is float:
		var s := ceili(v)
		if s >= 0:
			return "%d:%02d" % [s / 60, s % 60]
	return v


# --- What an expression means

## As data: a number, text, true or false, a list, { }, a blank "$who", or a sum "=waves * 2".
func _data(e: Dictionary):
	if _bad:
		return null
	match e.k:
		"number", "text", "bool":
			return e.v
		"name":
			if e.v in _names:
				return "$" + e.v
			if _values_known.has(e.v):
				return "=" + e.v
			return _wrong("There is no value or blank called \"%s\"." % e.v, "Names of groups, places and people stand in quotes: \"%s\"" % e.v, e.line)
		"table":
			if not e.map.is_empty() and not e.list.is_empty():
				return _wrong("This mixes a list with named entries.", "", e.line)
			if e.map.is_empty():
				return e.list.map(_data)
			var out := {}
			for f in e.map:
				out[_field(f[0])] = _data(f[1])
			return out
		"minus":
			if e.e.k == "number":
				return -e.e.v
		"nil":
			return _wrong("nil has no meaning here.", "Leave the entry out.", e.line)
	var text := _sum_text(e, 0)
	return null if _bad else "=" + text


func _condition(e):
	if _bad or not e is Dictionary:
		return null
	match e.k:
		"bool":
			return {"all": []} if e.v else {"any": []}
		"not":
			return {"not": _condition(e.e)}
		"name":
			if _values_known.has(e.v) and not e.v in _names:
				return {"value": e.v}
			if not e.v in _names:
				return _wrong("There is no value called \"%s\"." % e.v, "Declare it at the top of the script, outside of events: %s = false" % e.v, e.line)
			return {"is": "=" + e.v}
		"two":
			if e.op in ["and", "or"]:
				var list := []
				var here: Dictionary = e
				while true:
					list.push_front(_condition(here.r))
					if here.l.k == "two" and here.l.op == e.op and not here.l.has("p"):
						here = here.l
						continue
					list.push_front(_condition(here.l))
					break
				return {"all" if e.op == "and" else "any": list}
			if e.op in COMPARE:
				return _compared(e)
		"call":
			if e.f in ["all", "any"]:
				return {e.f: e.args.map(_condition)}
			if e.f == "value":
				var got = _fill(e, {"value": null}, [], words.get("conditions", {}).get("value", {}), "value")
				return got
			return _call(e, "conditions")
	return _wrong("This is neither true nor false.", "Compare it with something, such as: men(\"platoon\") <= 6", e.get("line", 0))


# men("platoon") <= 6, waves >= 2, way == "north". Whatever has no word of its own becomes {"is": "=..."}.
func _compared(e: Dictionary):
	if e.l.k == "name" and _values_known.has(e.l.v) and not e.l.v in _names and e.r.k in ["number", "text", "bool", "minus"]:
		var to = _data(e.r)
		match e.op:
			"==": return {"value": e.l.v, "equals": to}
			"~=": return {"not": {"value": e.l.v, "equals": to}}
			">=": return {"value": e.l.v, "at_least": to}
			"<=": return {"value": e.l.v, "at_most": to}
	if e.l.k == "call" and e.l.f in COUNTED and e.r.k == "number" and e.r.v is int:
		var c = _call(e.l, "conditions")
		if _bad:
			return null
		var most: bool = words.get("conditions", {}).get(e.l.f, {}).get("may", {}).has("at_most")
		if not c.has("at_least") and not c.has("at_most") and (most or e.op in [">", ">="]):
			match e.op:
				">=": c["at_least"] = e.r.v
				"<=": c["at_most"] = e.r.v
				">": c["at_least"] = e.r.v + 1
				"<": c["at_most"] = e.r.v - 1
				"==", "~=":
					c["at_least"] = e.r.v
					c["at_most"] = e.r.v
			return {"not": c} if e.op == "~=" else c
	var text := _sum_text(e, 0)
	return null if _bad else {"is": "=" + text}


## A sum in one fixed way of writing. The same grammar is read again by whoever works it out.
func _sum_text(e: Dictionary, around: int) -> String:
	if _bad:
		return ""
	match e.k:
		"number":
			return _number(e.v)
		"text":
			return _quoted(e.v)
		"bool":
			return "true" if e.v else "false"
		"name":
			if not e.v in _names and not _values_known.has(e.v):
				_wrong("There is no value called \"%s\"." % e.v, "Declare it at the top of the script, outside of events: %s = 0" % e.v, e.line)
			return e.v
		"minus":
			return "-" + _sum_text(e.e, 7)
		"not":
			return "not " + _sum_text(e.e, 7)
		"two":
			var p: int = POWER[e.op]
			var text := "%s %s %s" % [_sum_text(e.l, p if not e.op in COMPARE else p + 1), e.op, _sum_text(e.r, p + 1)]
			return "(%s)" % text if p < around else text
		"call":
			if e.f.begins_with("math.") and MATH.has(e.f.trim_prefix("math.")):
				var need: int = MATH[e.f.trim_prefix("math.")]
				if e.args.size() != need:
					_wrong("%s takes %d numbers." % [e.f, need], "", e.line)
				return "%s(%s)" % [e.f, ", ".join(e.args.map(func(a): return _sum_text(a, 0)))]
			if e.f in IN_SUMS and (e.args.size() == 1 or e.f == "notices" and e.args.size() == 2):
				return "%s(%s)" % [e.f, ", ".join(e.args.map(func(a): return _sum_text(a, 0)))]
	if e.k == "call" and _word_of("steps", e.f) == "" and _word_of("conditions", e.f) == "":
		_wrong("There is nothing called %s." % e.f, "The words are in words.md." if _nearest(e.f, "steps") == "" else "Did you mean %s?" % _nearest(e.f, "steps"), e.line)
		return ""
	_wrong("%s can't be part of a sum." % (e.f if e.k == "call" else "This"), "Sums know numbers, values, men(...), vehicles(...), men_at_start(...), vehicles_at_start(...), men_lost(...), vehicles_lost(...), players(...), notices(...), math.min, math.max, math.floor, math.abs and math.random(from, to).", e.get("line", 0))
	return ""


# --- Expressions

func _expression(least := 0) -> Dictionary:
	_deep += 1
	if _deep > DEEP:
		_wrong("This is nested too deeply.")
	var left := _single()
	left["h"] = _height(left)
	while not _bad and (_now().k in ["op", "name"]) and POWER.has(_now().v) and POWER[_now().v] > least:
		var line: int = _now().line
		var op: String = _next().v
		left = {"k": "two", "op": op, "l": left, "r": _expression(POWER[op]), "line": line}
		left["h"] = _height(left)
		if left.h > CHAIN:
			_wrong("This is too long for one line.", "Split it into several conditions or results.")
	if not _bad and _is_op(".."):
		_wrong("Texts can't be put together.", "Write the whole text, or one for each case.")
	_deep -= 1
	return left


# How many levels of parts an expression has. Whoever goes through it later goes one step deeper for each.
static func _height(e: Dictionary) -> int:
	var most := 0
	for part in [e.get("e"), e.get("l"), e.get("r")] + e.get("args", []) + e.get("list", []) + e.get("map", []).map(func(f): return f[1]):
		if part is Dictionary:
			most = maxi(most, part.get("h", 1))
	return most + 1


func _single() -> Dictionary:
	var nothing := {"k": "nil", "line": _now().line}
	if _bad:
		return nothing
	var t := _now()
	var line: int = t.line
	match t.k:
		"number", "text":
			_next()
			return {"k": t.k, "v": t.v, "line": line}
		"op":
			if t.v == "(":
				_next()
				var e := _expression()
				if not _bad:
					_need_op(")")
				e["p"] = true
				return e
			if t.v == "{":
				return _table()
			if t.v == "-":
				_next()
				return {"k": "minus", "e": _expression(6), "line": line}
		"name":
			if t.v in ["true", "false"]:
				_next()
				return {"k": "bool", "v": t.v == "true", "line": line}
			if t.v == "nil":
				_next()
				return nothing
			if t.v == "not":
				_next()
				return {"k": "not", "e": _expression(6), "line": line}
			if t.v == "function":
				_wrong("A function can't stand here.", "Only an event has one, as run = function(e) ... end.")
				return nothing
			if t.v not in RESERVED:
				_next()
				var parts := PackedStringArray([t.v])
				while _is_op(".") or _is_op(":"):
					_next()
					parts.append(str(_next().v))
				var n := ".".join(parts)
				if _cause == "" and _names.slice(0, 1) == ["it"] and parts.size() == 2 and CAUSE.has(parts[1]):
					_wrong("There is no %s here." % n, "The function has to take it: run = function(%s)" % parts[0], line)
					return {"k": "name", "v": "", "line": line}
				if _cause != "" and n.begins_with(_cause + "."):
					if not CAUSE.has(n.substr(_cause.length() + 1)):
						_wrong("There is no %s." % n, "What set the event off: %s.who, who was seen: %s.seen, where: %s.seen_at" % [_cause, _cause, _cause], line)
					return {"k": "name", "v": CAUSE.get(n.substr(_cause.length() + 1), ""), "line": line}
				if n == "value" and _is_op("(") and _t[_i + 1].k == "text" and _t[_i + 2].v is String and _t[_i + 2].v == ")" and _values_known.has(_t[_i + 1].v):
					return {"k": "name", "v": _arguments()[0].v, "line": line}
				if _is_op("("):
					return {"k": "call", "f": n, "args": _arguments(), "line": line}
				if _now().k == "text" or _is_op("{"):        # send "column" is Lua, too
					return {"k": "call", "f": n, "args": [_single()], "line": line}
				return {"k": "name", "v": n, "line": line}
	if _is_op("/") and _i > 0 and _t[_i - 1].k == "op" and _t[_i - 1].v == "/":
		_wrong("A comment begins with --, not with //.", "-- like this")
	_wrong("Here should be a value, not %s." % _seen(), "")
	return nothing


func _arguments() -> Array:
	var args := []
	if not _need_op("("):
		return args
	while not _bad and not _is_op(")"):
		args.append(_expression())
		if not _bad and not _is_op(")"):
			_need_op(",", "Things in brackets are parted by commas.")
	if not _bad:
		_next()
	return args


func _table() -> Dictionary:
	var keys := {}
	var out := {"k": "table", "list": [], "map": [], "line": _now().line}
	_next()
	while not _bad and not _is_op("}"):
		var key = null
		if _is_word("event") and _now().first and _now().col == 0:
			_wrong("The event before this isn't closed.", "An event ends with }).")
			break
		var ahead: Dictionary = _t[_i + 1] if _i + 1 < _t.size() else _now()
		if _now().k == "name" and ahead.k == "op" and ahead.v == "=":
			if _now().v in RESERVED:
				_wrong("\"%s\" is a word of Lua's own." % _now().v, "Here it is called %s." % FIELD_NAMES.get(_now().v, "[\"%s\"]" % _now().v))
				break
			key = _next().v
			_next()
		elif _is_op("["):
			_next()
			if _now().k != "text":
				_wrong("Here should be a name in quotes.", "")
				break
			key = _next().v
			if not _need_op("]") or not _need_op("="):
				break
		var v := _steps_of_event() if key == "run" and _run != "" and _is_word("function") else _expression()
		if key == null:
			out.list.append(v)
		else:
			if keys.has(key):
				_wrong("%s is there twice." % key, "")
			keys[key] = true
			out.map.append([key, v])
		if not _bad and not _is_op("}") and not _take_op(";"):
			_need_op(",", "Entries are parted by commas.")
	if not _bad:
		_next()
	return out


# === Writing ====================================================================================

## `parts` is a scenario, or only its values, own_steps and events.
func write(parts: Dictionary) -> String:
	_values_known = {}
	_functions = _known_functions.duplicate(true)
	_types = _known_types.duplicate()
	var values: Dictionary = parts.values if parts.get("values") is Dictionary else {}
	var own: Dictionary = parts.own_steps if parts.get("own_steps") is Dictionary else {}
	var events: Dictionary = parts.events if parts.get("events") is Dictionary else {}
	for n in _known_values + values.keys():
		_values_known[n] = true
	for n in own:
		if _good_name(n) and own[n] is Dictionary and own[n].get("blanks", {}) is Dictionary:
			_functions[n] = own[n].get("blanks", {}).keys()
			_types[n] = own[n].get("blanks", {})
	var blocks := []
	var some := ""
	for n in values:
		some += _or_json(_value_text(n, values[n]), "values", n, values[n])
	if some != "":
		blocks.append(some)
	for n in own:
		blocks.append(_or_json(_function_text(n, own[n]), "own_steps", n, own[n]))
	for n in events:
		blocks.append(_or_json(_event_text(n, events[n]), "events", n, events[n]))
	return "\n".join(blocks)


## Own steps, each saying that it has no blanks if it left that out, because a function always says it. Otherwise it stays JSON.
static func with_blanks(own: Dictionary) -> Dictionary:
	var out := own.duplicate()
	for n in out:
		if out[n] is Dictionary and not out[n].has("blanks"):
			out[n] = out[n].merged({"blanks": {}})
	return out


func _good_name(n: String) -> bool:
	return _ident(n) and not n in OWN and _word_of("steps", n) == "" and _word_of("conditions", n) == "" and not STEP_NAMES.has(n)


static func _ident(n: String) -> bool:
	return n.is_valid_ascii_identifier() and not n in RESERVED


## The script of one entry, or its JSON if the script would lose something of it.
func _or_json(text: String, part: String, n: String, e) -> String:
	return text if text != "" and _reads_as(text, part, n, e) else "%s_json(%s, %s)\n" % [part.trim_suffix("s"), _quoted(n), _quoted(JSON.stringify(e, "", false, true))]


static func _is_too_deep(v, room := CHAIN) -> bool:
	if v is Dictionary:
		v = v.values()
	return v is Array and (room <= 0 or v.any(func(x): return _is_too_deep(x, room - 1)))


func _value_text(n: String, v) -> String:
	if not v is Dictionary or _is_too_deep(v):
		return ""
	var note := _comment(v, 0)
	var rest: Dictionary = v.duplicate()
	if note != "":
		rest.erase("note")
	if _good_name(n) and v.get("type") in ["number", "switch", "word"] and v.has("start"):
		var fits: bool = {"number": v.start is int or v.start is float, "switch": v.start is bool, "word": v.start is String}[v.type]
		rest.erase("type")
		rest.erase("start")
		if rest.is_empty() and fits:
			return "%s%s = %s\n" % [note, n, _plain(v.start)]
		return "%s%s = %s(%s%s)\n" % [note, n, v.type, _plain(v.start), ", " + _table_text(rest) if not rest.is_empty() else ""]
	return "%svalue(%s, %s)\n" % [note, _quoted(n), _table_text(rest)]


func _function_text(n: String, step) -> String:
	if not step is Dictionary or not _good_name(n) or not _functions.has(n) or not step.get("blanks") is Dictionary or not step.get("do") is Array or _is_too_deep(step):
		return ""
	_names = _functions[n].duplicate()
	var out := _comment(step, 0)
	for key in ABOVE:
		if step.has(key):
			var said: Variant = step[key]
			if not said is String or said == "" or said != said.strip_edges() or said.contains("\n") or said.contains("\r"):
				return ""
			out += "---@%s %s\n" % [key, said]
	for b in step.blanks:
		out += "---@param %s %s\n" % [b, str(step.blanks[b])]
	return out + "function %s(%s)\n%send\n" % [n, ", ".join(_functions[n]), _block_text(step["do"], 1)]


func _event_text(n: String, e) -> String:
	_names = ["it", "seen", "seen_at"]
	_cause = "e"
	var out := ""
	if e is Dictionary and (e.get("when") is Dictionary or not e.has("when")) and e.get("do") is Array and not _is_too_deep(e):
		out = _comment(e, 0) + "event(%s, {\n" % _quoted(n)
		if not e.has("when"):
			out += "  when = nil,\n"
		for key in e:
			if key == "when":
				out += "  when = %s,\n" % _condition_text(e.when)
			elif key == "stays_true":
				out += "  stays_true = %s,\n" % _typed(e[key], "time")
			elif key == "repeat" and e[key] is Dictionary:
				out += "  again = { %s },\n" % ", ".join(e[key].keys().map(func(k): return "%s = %s" % [_key(k), _typed(e[key][k], "time" if k == "rest" else "")]))
			elif key != "do" and not (key == "note" and _comment(e, 0) != ""):
				out += "  %s = %s,\n" % [_key(key), _plain(e[key])]
		out += "  run = function(e)\n%s  end,\n})\n" % _block_text(e["do"], 2)
	_cause = ""
	return out


# The proof that nothing is lost: what was written is read again and compared.
func _reads_as(text: String, part: String, n: String, e) -> bool:
	var other = get_script().new()
	other.setup(words)
	other._known_values = _values_known.keys()
	other._known_functions = _functions
	other._known_types = _types
	var got: Dictionary = other.read(text)
	return got.found.is_empty() and got[part].has(n) and _same(got[part][n], e)


static func _same(a, b) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return a == b or is_equal_approx(a, b)  # reading a long fraction can change its last digit
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary:
		return a.size() == b.size() and a.keys().all(func(k): return b.has(k) and _same(a[k], b[k]))
	if a is Array:
		return a.size() == b.size() and range(a.size()).all(func(i): return _same(a[i], b[i]))
	return a == b


func _comment(e: Dictionary, deep: int) -> String:
	if not e.get("note") is String or e.note.contains("\r"):
		return ""
	return "".join(Array(e.note.split("\n")).map(func(l): return "  ".repeat(deep) + ("-- " + l).strip_edges(false, true) + "\n"))


func _block_text(list, deep: int) -> String:
	var out := ""
	if not list is Array:
		return out
	var room := "  ".repeat(deep)
	var before := _names.duplicate()
	for i in list.size():
		var s = list[i]
		if not s is Dictionary:
			continue
		if s.keys() == ["note"] and _comment(s, deep) != "":
			out += ("\n" if out != "" else "") + _comment(s, deep) + ("\n" if i < list.size() - 1 else "")
			continue
		if i > 0 and s.has("note") and _comment(s, deep) != "" and not out.ends_with("\n\n"):
			out += "\n"
		out += _step_text(s, deep, room)
	_names = before
	return out


func _step_text(s: Dictionary, deep: int, room: String) -> String:
	var note := _comment(s, deep)
	var bare: Dictionary = s.duplicate()
	if note != "":
		bare.erase("note")
	var keys := bare.keys()
	if _has_blank(bare):
		return "%s%s%s\n" % [note, room, _as_json(bare)]
	if bare.get("if") is Dictionary and bare.get("then") is Array and (keys.size() == 2 or keys.size() == 3 and bare.get("else") is Array):
		var out := "%s%sif %s then\n%s" % [note, room, _condition_text(bare["if"]), _block_text(bare.then, deep + 1)]
		var other = bare.get("else")
		while other is Array:
			if other.size() == 1 and other[0] is Dictionary and other[0].get("if") is Dictionary and other[0].get("then") is Array \
					and other[0].size() == (3 if other[0].get("else") is Array else 2):
				out += "%selseif %s then\n%s" % [room, _condition_text(other[0]["if"]), _block_text(other[0].then, deep + 1)]
				other = other[0].get("else")
				continue
			out += "%selse\n%s" % [room, _block_text(other, deep + 1)]
			break
		return out + room + "end\n"
	if bare.get("do") is Array:
		if keys.size() == 2 and bare.get("while") is Dictionary:
			return "%s%swhile %s do\n%s%send\n" % [note, room, _condition_text(bare["while"]), _block_text(bare["do"], deep + 1), room]
		var n = bare.get("as")
		var list = bare.get("each")
		if keys.size() == 3 and n is String and _ident(n) and (list is Array or list is Dictionary and list.keys() in [["of"], ["list"]]):
			return note + room + _loop_text("for _, %s in ipairs(%s) do" % [n, _plain(list) if list is Array else ("groups_of(%s)" % _plain(list.of) if list.has("of") else "groups_in(%s)" % _plain(list.list))], n, bare["do"], deep)
	if bare.get("repeat") is Array and bare.has("times") and keys.size() == (3 if bare.has("as") else 2):
		var n = bare.get("as", "_")
		if n is String and (n == "_" or _ident(n)):
			return note + room + _loop_text("for %s = 1, %s do" % [n, _plain(bare.times)], n, bare["repeat"], deep)
	if keys == ["aside"] and bare.aside is Array:
		return "%s%sif false then\n%s%send\n" % [note, room, _block_text(bare.aside, deep + 1), room]
	if keys.size() == 2 and bare.get("let") is String and _ident(bare["let"]) and bare.has("to"):
		_names.append(bare["let"])
		return "%s%slocal %s = %s\n" % [note, room, bare["let"], _plain(bare.to)]
	if keys == ["return"] or keys == ["break"]:
		return note + room + keys[0] + "\n"
	if bare.get("as") is String and _ident(bare["as"]) and words.get("steps", {}).get(keys[0], {}).has("gives"):
		var n: String = bare["as"]
		bare.erase("as")
		var line := _line_of(bare, deep)
		if not n in _names:
			_names.append(n)
		return "%s%slocal %s = %s\n" % [note, room, n, line]
	return note + room + _line_of(bare, deep) + "\n"


func _loop_text(head: String, n: String, steps: Array, deep: int) -> String:
	var before := _names.duplicate()
	_names.append(n)
	var out := "%s\n%s%send\n" % [head, _block_text(steps, deep + 1), "  ".repeat(deep)]
	_names = before
	return out


func _line_of(s: Dictionary, deep := 0) -> String:
	var keys := s.keys()
	if s.get("set") is String and keys.size() == 2 and s.has("to") and _settable(s["set"]):
		return "%s = %s" % [s["set"], _plain(s.to)]
	if s.get("add") is String and keys.size() == 2 and _settable(s.add):
		if s.get("by") is int or s.get("by") is float:
			return "%s = %s %s %s" % [s.add, s.add, "+" if s.by >= 0 else "-", _number(absf(s.by) if s.by is float else absi(s.by))]
		if s.get("by") is String and _plain(s.by) != _quoted(s.by):
			var by := _plain(s.by)
			return "%s = %s + %s" % [s.add, s.add, "(%s)" % by if by.contains(" ") else by]
	if s.get("use") is String and _functions.has(s.use):
		return _call_text(s.use, "", _functions[s.use], s, ["use"], deep, {"with": _types.get(s.use, {})})
	for w in s:
		if words.get("steps", {}).has(w):
			var about: Dictionary = words.steps[w]
			return _call_text(STEP_NAMES.get(w, w), w, about.get("with", {}).keys() + _first_may(w, about), s, [w], deep, about)
	return _as_json(s)


static func _as_json(e: Dictionary) -> String:
	return "json(%s)" % _quoted(JSON.stringify(e, "", false, true))


# Something in it isn't filled in yet. Lua has no word for that, so only this step or condition is written as JSON, and not
# all of its trigger. The steps and conditions inside look after themselves.
func _has_blank(e: Variant) -> bool:
	if e is Array:
		return e.any(_has_blank)
	if not e is Dictionary:
		return e == null
	for key in e:
		var inside: bool = e[key] is Array and key in ["then", "else", "do", "repeat", "aside", "all", "any"] or e[key] is Dictionary \
			and (key in ["if", "while", "not"] or words.get("steps", {}).get(key, {}).get("takes") == "condition")
		if not inside and _has_blank(e[key]):
			return true
	return false


func _settable(n: String) -> bool:
	return _values_known.has(n) and _good_name(n) and not n in _names


func _call_text(n: String, w: String, needed: Array, s: Dictionary, used: Array, deep: int, about := {}) -> String:
	var args := []
	if w != "":
		args.append(_condition_text(s[w]) if about.get("takes") == "condition" and s[w] is Dictionary else _typed(s[w], str(about.get("takes", ""))))
	var types: Dictionary = about.get("with", {}).merged(about.get("may", {}))
	used = used.duplicate()
	for f in needed:
		if not s.has(f):
			break
		args.append(_typed(s[f], str(types.get(f, ""))))
		used.append(f)
	var rest := {}
	for k in s:
		if not k in used:
			rest[k] = s[k]
	if not rest.is_empty():
		args.append(_table_text(rest, types))
	elif not args.is_empty() and args[-1] == "{}" or args.size() > 0 and args[-1].begins_with("{ "):
		args.append("{}")         # so that the last thing isn't taken for { more }
	return "%s(%s)" % [n, ", ".join(args)]


func _condition_text(c, inside := "") -> String:
	if not c is Dictionary:
		return "json(\"null\")"
	if _has_blank(c):
		return _as_json(c)
	var keys: Array = c.keys()
	if keys.size() == 1 and (c.get("all") is Array or c.get("any") is Array):
		var w: String = keys[0]
		if c[w].is_empty():
			return "true" if w == "all" else "false"
		if c[w].size() == 1:
			return "%s(%s)" % [w, _condition_text(c[w][0])]
		var text: String = (" and " if w == "all" else " or ").join(c[w].map(func(x): return _condition_text(x, w)))
		return "(%s)" % text if inside != "" else text
	if keys.size() == 1 and c.get("not") is Dictionary:
		return "not " + _condition_text(c["not"], "not")
	if keys.size() == 1 and c.get("is") is String and c["is"].begins_with("=") and c["is"].substr(1) in _names:
		return _plain("$" + c["is"].substr(1))       # whether a step gave something: if helper then
	if keys.size() == 1 and c.get("is") is String and c["is"].begins_with("=") and _plain(c["is"]) != _quoted(c["is"]):
		var text := _plain(c["is"])
		return "(%s)" % text if inside != "" else text
	if c.get("value") is String and _settable(c.value):
		if keys.size() == 1:
			return c.value
		for f in {"equals": "==", "at_least": ">=", "at_most": "<="}:
			if keys.size() == 2 and c.has(f) and (c[f] is int or c[f] is float or c[f] is bool or c[f] is String):
				var text: String = "%s %s %s" % [c.value, {"equals": "==", "at_least": ">=", "at_most": "<="}[f], _plain(c[f])]
				return "(%s)" % text if inside == "not" else text
	for w in c:
		if words.get("conditions", {}).has(w) and not w in ["all", "any", "not"]:
			var about: Dictionary = words.conditions[w]
			var needed: Array = about.get("with", {}).keys() + _first_may(w, about)
			if w in COUNTED and c.has("at_least") != c.has("at_most"):
				var f: String = "at_least" if c.has("at_least") else "at_most"
				if (c[f] is int or c[f] is float) and c[f] == floorf(c[f]) and c[f] >= 0:
					var rest: Dictionary = c.duplicate()
					rest.erase(f)
					var text := "%s %s %s" % [_call_text(w, w, needed, rest, [w], 0, about), ">=" if f == "at_least" else "<=", _number(c[f])]
					return "(%s)" % text if inside == "not" else text
			return _call_text(w, w, needed, c, [w], 0, about)
	return _as_json(c)


static func _key(k: String) -> String:
	k = FIELD_NAMES.get(k, k)
	return k if _ident(k) else "[%s]" % _quoted(k)


# Times are seconds in the script.
func _typed(v, type: String) -> String:
	if type == "time" and v is String and v.contains(":"):
		var s: int = v.get_slice(":", 0).to_int() * 60 + v.get_slice(":", 1).to_int()
		if _time_of(s) == v:
			return str(s)
	return _plain(v)


func _table_text(d: Dictionary, types := {}) -> String:
	return "{ %s }" % ", ".join(d.keys().map(func(k): return "%s = %s" % [_key(str(k)), _typed(d[k], str(types.get(k, "")))])) if not d.is_empty() else "{}"


func _plain(v) -> String:
	if v is Dictionary:
		return _table_text(v)
	if v is Array:
		return "{ %s }" % ", ".join(v.map(_plain)) if not v.is_empty() else "{}"
	if v is String:
		if v.begins_with("$") and _cause != "" and v.substr(1) in _names and CAUSE.find_key(v.substr(1)) != null:
			return "%s.%s" % [_cause, CAUSE.find_key(v.substr(1))]
		if v.begins_with("$") and v.substr(1) in _names and _ident(v.substr(1)):
			return v.substr(1)
		if v.begins_with("=") and _is_sum(v.substr(1)):
			return v.substr(1)
		return _quoted(v)
	if v is bool:
		return "true" if v else "false"
	return _number(v) if v is int or v is float else "nil"


## A sum such as "=waves * 2" as a tree, for whoever works it out or checks its names. {} if it can't be read.
## {"k": "number"|"text"|"bool", "v"}, {"k": "name", "v"}, {"k": "minus"|"not", "e"}, {"k": "two", "op", "l", "r"}, {"k": "call", "f", "args"}
func sum(text: String) -> Dictionary:
	_found = []
	_bad = false
	_deep = 0
	_names = []
	_cause = ""
	if text.length() > 1000 or not text.begins_with("=") or not _split(text.substr(1)):
		return {}
	_i = 0
	var e := _expression()
	return {} if _bad or _now().k != "eof" or not _adds_up(e) else e


# Whether all of it can be worked out: no lists, no conditions, no unknown functions.
static func _adds_up(e: Dictionary) -> bool:
	match e.k:
		"number", "text", "bool":
			return true
		"name":
			return _ident(e.v)
		"minus", "not":
			return _adds_up(e.e)
		"two":
			return _adds_up(e.l) and _adds_up(e.r)
		"call":
			if e.f in IN_SUMS:
				return e.args.size() in ([1, 2] if e.f == "notices" else [1]) and e.args.all(func(a): return a.k in ["text", "name"] and _adds_up(a))
			return e.f.begins_with("math.") and MATH.get(e.f.trim_prefix("math."), -1) == e.args.size() and e.args.all(_adds_up)
	return false


# A sum that isn't written in the fixed way stays a text in quotes, so that it comes back as it was.
func _is_sum(text: String) -> bool:
	var other = get_script().new()
	other.setup(words)
	other._values_known = _values_known
	other._names = _names
	other._cause = _cause
	if not other._split(text):
		return false
	var e: Dictionary = other._expression()
	return not other._bad and other._now().k == "eof" and other._data(e) is String and other._data(e) == "=" + text


static func _number(v) -> String:
	if v == floorf(v) and absf(v) < 1e15:
		return str(int(v))
	return JSON.stringify(v, "", false, true)


static func _quoted(text: String) -> String:
	var out := PackedStringArray()
	for c in text:
		match c:
			"\\", "\"":
				out.append("\\" + c)
			"\n":
				out.append("\\n")
			"\r":
				out.append("\\r")
			"\t":
				out.append("\\t")
			_:
				out.append(c if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127 else "\\%03d" % c.unicode_at(0))
	return "\"%s\"" % "".join(out)
