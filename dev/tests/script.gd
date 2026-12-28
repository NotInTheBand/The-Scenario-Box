extends SceneTree
# Tests of the mission script: format/script.gd. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/script.gd [-- a part of a test's name, and a number for other dice]
# The main promise: whatever a scenario holds comes back from the script exactly as it was. Any script error counts as a failure.

const HOME := "res://scenario_box/"
const ODD := ["a", "bridge", "end", "men", "it", "x y", "", "7up", "@t.a", "$who", "$it", "$i", "=waves * 2", "=waves*2", "=(", "0:40", "90", "1:75",
	"\"q\"", "back\\slash", "line\nbreak", "rifles:6", "é", "true", "nil", "waves", "alarm", "found"]
const REST := {"values": {"waves": {"type": "number", "start": 0}, "alarm": {"type": "switch", "start": false}},
	"own_steps": {"fall_back": {"blanks": {"who": "group", "to": "place"}, "do": []}}}

# What a maker or an assistant may write by mistake, and a part of what the reader has to say
const MISTAKES := [
	["event(\"a\", { when = dead(\"riker\") })", "needs both"],
	["event(\"a\", { when = dead(riker), run = function(e) end })", "Names of groups, places and people stand in quotes"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) sned(\"b\") end })", "Did you mean send?"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) dead(\"b\") end })", "a condition, not a step"],
	["event(\"a\", { when = send(\"b\"), run = function(e) end })", "a step, not a condition"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) x = 1 end })", "Declare it at the top"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) local x = 1 x = 2 end })", "can't be changed"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) talk(\"a\" .. \"b\") end })", "can't be put together"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) repeat send(\"b\") until true end })", "while not"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) for i = 2, 5 do end end })", "begins at 1"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) if alive(\"b\") then send(\"b\") end })", "\"end\" missing"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) send(e.whom) end })", "e.who"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) require(\"x\") end })", "small part of Lua"],
	["event(\"a\", { when = men(\"b\"), run = function(e) wait(\"x) end })", "has no end"],
	["event(\"a\", { when = dead(\"riker\"), run = function(e) wait(7\n if alive(\"b\") then end end })", "Here should be \",\", not"],
	["send(\"b\")", "Steps belong into an event"],
	["if alive(\"b\") then send(\"b\") end", "Only events, own steps and values"],
	["event(\"a\", { when = 5, run = function(e) end })", "neither true nor false"],
	["function send(x) end", "word of the Box already"],
]

const SAMPLE := """alarm = false
waves = number(0, { least = 0, most = 5 })

---@param who group
---@param to place
function fall_back(who, to)
  smoke(to)
  order(who, "withdraw", to)
end

-- The lookout calls it in, if they live long enough
event("lookout_sees_them", {
  when = notices("lookout", "west"),
  run = function(e)
    order("patrol", "move", e.seen_at)
    wait(4)
    if alive("lookout") then
      warn({ "guards", "reserve" }, e.seen)
      alarm = true
    end
  end,
})

event("riker_is_dead", {
  when = dead("riker") and not alarm,
  stays_true = 2,
  again = { most = 3, rest = 60 },
  run = function(e)
    local helper = nearest({ "reserve_1", "reserve_2" }, "mill", { calm = true })
    if helper then
      order(helper, "attack", "mill")
    end
    for i = 1, 3 do
      waves = waves + i
      wait(30 + 10 * waves)
    end
  end,
})
"""

var script_file
var words: Dictionary
var dice := RandomNumberGenerator.new()
var bad := 0
var ran := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)                 # a part that can't be loaded stops this function, and then this counts
	script_file = load(HOME + "format/script.gd")
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	var only := OS.get_cmdline_user_args()
	dice.seed = int(only[1]) if only.size() > 1 else 1
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
			catcher.errors.clear()
			var before := bad
			call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func scripter(rest := {}, remembered := []):
	var x = script_file.new()
	x.setup(words)
	x.know(rest, remembered)
	return x


# --- Tests

func test_a_script_comes_back_letter_by_letter() -> void:
	var x = scripter()
	var got: Dictionary = x.read(SAMPLE)
	check(got.found.is_empty(), str(got.found))
	check(got.events.riker_is_dead == {"when": {"all": [{"dead": "riker"}, {"not": {"value": "alarm"}}]}, "stays_true": "0:02", "repeat": {"most": 3, "rest": "1:00"}, "do": [
		{"nearest": ["reserve_1", "reserve_2"], "to": "mill", "calm": true, "as": "helper"},
		{"if": {"is": "=helper"}, "then": [{"order": "$helper", "do": "attack", "place": "mill"}]},
		{"repeat": [{"add": "waves", "by": "$i"}, {"wait": "=30 + 10 * waves"}], "times": 3, "as": "i"}]}, str(got.events.riker_is_dead))
	check(x.write(got) == SAMPLE, x.write(got))


func test_lines_lead_to_the_steps() -> void:
	var got: Dictionary = scripter().read(SAMPLE)
	var lines := SAMPLE.split("\n")
	for spot in {"events.lookout_sees_them.do.2.then.0": "warn(", "events.riker_is_dead.do.1.then.0": "order(helper", "events.riker_is_dead.do.2.repeat.1": "wait(30", "own_steps.fall_back.do.1": "order(who", "values.waves": "waves ="}.keys():
		check(got.lines.has(spot), "no line for " + spot)
	check(lines[got.lines["events.riker_is_dead.do.1.then.0"] - 1].contains("order(helper"), "the right line")


func test_every_mission_comes_back_as_it_was() -> void:
	var some := 0
	for folder in ["scenario_box/examples", "test_scenarios", "dev/tests"]:
		for path in files_in("res://" + folder):
			var s = JSON.parse_string(FileAccess.get_file_as_string(path))
			var known := ["bridge_blown", "trucks_saved"]
			var got: Dictionary = scripter({}, known).read(scripter({}, known).write(s))
			check(got.found.is_empty(), "%s: %s" % [path, got.found])
			for part in ["events", "own_steps", "values"]:
				for n in s.get(part, {}):
					some += 1
					check(script_file._same(got[part].get(n), s[part][n]), "%s: %s.%s" % [path, part, n])
	check(some > 80, "only %d entries were tried" % some)


func files_in(folder: String) -> Array:
	var out := []
	for d in DirAccess.get_directories_at(folder):
		out += files_in(folder + "/" + d)
	if folder.ends_with("/scenarios"):
		for f in DirAccess.get_files_at(folder):
			if f.ends_with(".json"):
				out.append(folder + "/" + f)
	return out


func test_mistakes_are_explained() -> void:
	for m in MISTAKES:
		var found: Array = scripter().read(m[0]).found
		check(not found.is_empty(), "accepted: " + m[0])
		if not found.is_empty():
			check((found[0].text + " " + found[0].fix).contains(m[1]), "%s\n    says: %s %s" % [m[0], found[0].text, found[0].fix])


## Slips of people who know another language, and what was left open. What is told has to be on the right line.
func test_slips_are_told_on_their_line() -> void:
	var event := "event(\"a\", {\n  when = dead(\"riker\"),\n  run = function(e)\n%s  end,\n})\n"
	for one in [
		["    if alive(\"b\") then\n      send(\"b\")\n    wait(3)\n", 4, "missing for this \"if\""],
		["    if alive(\"b\") then\n      for i = 1, 3 do\n        send(\"b\")\n    end\n", 5, "missing for this \"for\""],
		["    if alive(\"b\") then\n      wait(1)\n    else if alive(\"c\") then\n      wait(2)\n    end\n", 4, "Write elseif"],
		["    wait(3)\n    end\n", 6, "too many"],
		["    waves += 1\n", 4, "waves = waves + "], ["    waves++\n", 4, "waves = waves + 1"],
		["    if waves = 3 then\n    end\n", 4, "write =="], ["    if waves != 3 then\n    end\n", 4, "~="],
		["    if alive(\"b\") && alive(\"c\") then\n    end\n", 4, "and waves"], ["    if alive(\"b\") || alive(\"c\") then\n    end\n", 4, "or waves"],
		["    if !alive(\"b\") then\n    end\n", 4, "not dead"], ["    wait(1) // for the smoke\n", 4, "begins with --"],
		["    send(“b”)\n", 4, "straight"], ["    for i = 1, 6, 2 do\n    end\n", 4, "up by 1"],
	]:
		var text: String = event % one[0]
		for more in ["", "\nevent(\"b\", { when = dead(\"riker\"), run = function(e) end })\n"]:
			var found: Array = scripter().read("waves = 0 " + text + more).found
			check(not found.is_empty() and found[0].line == one[1] and (found[0].text + " " + found[0].fix).contains(one[2]), "%s\n    says: %s" % [text, found.slice(0, 1)])
	var open: Array = scripter().read((event % "    wait(1)\n").trim_suffix("})\n") + "\nevent(\"b\", { when = dead(\"riker\"), run = function(e) end })").found
	check(open[0].line == 7 and open[0].text.contains("before this isn't closed"), "an event without its last brackets: %s" % [open])
	open = scripter().read((event % "    send(e.who)\n").replace("function(e)", "function()")).found
	check(open[0].line == 4 and open[0].fix.contains("function(e)"), "a function that takes nothing: %s" % [open])


## A trigger that isn't finished stays readable: only what is still empty is JSON.
func test_empty_blanks_dont_hide_the_rest() -> void:
	var step := {"order": "guard", "do": "attack", "place": null}
	for e in [
		{"when": {"dead": "riker"}, "do": [{"wait": "0:05"}, step, {"send": "guard"}]},
		{"when": {"all": [{"dead": "riker"}, {"gone": null}]}, "do": [{"if": {}, "then": [step, {"wait": "0:05"}]}, {"send": "guard"}]},
		{"when": {"not": {}}, "do": [{"wait_until": {"dead": null}}, {"while": {"dead": "riker"}, "do": [step]}, {"send": "guard"}]},
		{"do": [{"send": "guard"}]}, {"do": [], "name": "New"},
	]:
		var text: String = scripter().write({"events": {"new": e}})
		var got: Dictionary = scripter().read(text)
		check(text.begins_with("event(\"new\", {") and (e["do"].is_empty() or text.contains("    send(\"guard\")\n")), "still a script: " + text)
		check(got.found.is_empty() and JSON.stringify(got.events, "", true) == JSON.stringify({"new": e}, "", true), "and comes back: %s" % [got])
	check(not scripter().read("event(\"new\", { run = function(e) end })").found.is_empty(), "an event says when, even if that is nil")


func test_names_are_gone_after_their_block() -> void:
	var event := "event(\"a\", { when = dead(\"riker\"), run = function(e) if alive(\"b\") then local x = 5 wait(x) %s end })"
	check(not scripter().read(event % "end wait(x)").found.is_empty(), "x is used after its block")
	for good in ["else local x = 6 wait(x) end", "end local x = 7 wait(x)"]:
		var got: Dictionary = scripter().read(event % good)
		check(got.found.is_empty(), "%s: %s" % [good, got.found])


func test_whatever_has_no_form_comes_back() -> void:
	var deep = {"wait": "0:01"}
	for i in 300: deep = {"if": {"alive": "a"}, "then": [deep]}
	var chain := {"any": []}
	for i in 400: chain.any.append({"dead": "p%d" % i})
	var parts := {
		"values": {"good": {"type": "number", "start": 1}, "send": {"type": "number", "start": 1}, "my value": {"type": "switch", "start": true}, "odd": 5, "nothing": null, "more": {"type": "word", "start": "a", "of": ["a"], "x": {"y": [1, "2"]}}, "plain": {}},
		"own_steps": {"good": {"blanks": {"who": "group"}, "do": [{"send": "$who"}]}, "send": {"blanks": {}, "do": []}, "my step": {"blanks": {}, "do": [{"wait": "0:01"}]}, "bare": {"do": [{"wait": "0:01"}]},
			"more": {"blanks": {"who": "group"}, "do": [], "more": 5}, "odd": 5, "types": {"blanks": {"who": 7, "b c": "group"}, "do": []}, "name": {"blanks": {}, "do": [], "name": "Falls back\nand on"}},
		"events": {"calls": {"when": {"dead": "riker"}, "do": [{"use": "more", "who": "a"}, {"use": "my step"}, {"use": "send"}, {"use": "bare"}]}, "odd": 5, "deep": {"when": {"dead": "riker"}, "do": [deep]}, "chain": {"when": chain, "do": []}}}
	var x = scripter()
	var text: String = x.write(parts)
	var got: Dictionary = x.read(text)
	check(got.found.is_empty(), str(got.found).left(300))
	for part in parts:
		check(got[part].keys() == parts[part].keys(), "%s: %s" % [part, got[part].keys()])
		for n in parts[part]: check(JSON.stringify(got[part].get(n)) == JSON.stringify(JSON.parse_string(JSON.stringify(parts[part][n]))) if n == "deep" else x._same(got[part].get(n), parts[part][n]), "%s %s came back as something else" % [part, n])


func test_own_steps_with_name_and_folder() -> void:
	var step := {"name": "Fight for a line", "folder": "Own steps", "note": "Fifteen seconds.\n\nThree men do.", "blanks": {"at": "place"}, "do": [{"smoke": "$at"}]}
	var text: String = scripter().write({"own_steps": {"fight_for": step}})
	check(text.begins_with("-- Fifteen seconds.\n--\n-- Three men do.\n---@name Fight for a line\n---@folder Own steps\n---@param at place\nfunction fight_for(at)\n"), text)
	check(scripter().read(text).own_steps.fight_for == step, str(scripter().read(text)))
	var bare := {"bare": {"folder": "Own steps", "do": []}, "odd": 5}
	check(scripter().write({"own_steps": script_file.with_blanks(bare)}).begins_with("---@folder Own steps\nfunction bare()\n") and not bare.bare.has("blanks"), "without blanks")
	var twice: Dictionary = scripter().read("---@name One\n---@name Two\n---@folder\nfunction x()\nend\n")
	check(twice.found.is_empty() and twice.own_steps.x == {"blanks": {}, "do": [], "name": "One", "note": "@name Two\n@folder"}, "nothing said above it gets lost: %s" % twice)


func test_random_own_steps_come_back() -> void:
	var said := ["Falls back", "What they do", " room", "a  b", "", "@name x", "two\nlines", "x\nfunction evil()\nend", "é -- [[", 5, "@param who place", "\tx"]
	var raw := 0
	for i in 1500:
		var step := {"do": some_steps()}
		if dice.randi() % 4: step["blanks"] = [{}, {"who": "group"}, {"who": "group", "to": "place"}][dice.randi() % 3]
		for key in ["name", "folder", "note"]:
			if dice.randi() % 2: step[key] = said[dice.randi() % (2 if dice.randi() % 3 else said.size())]
		var text: String = scripter(REST).write({"own_steps": {"mine": step}})
		raw += int(text.begins_with("own_step_json"))
		var got: Dictionary = scripter(REST).read(text)
		if not got.found.is_empty() or got.own_steps.keys() != ["mine"] or not script_file._same(got.own_steps.mine, step):
			check(false, "lost: %s\n%s\n%s" % [JSON.stringify(step), text, got.found])
			return
	check(raw < 1100, "%d of 1500 have no form of their own" % raw)


func test_a_hostile_script_is_read_quickly() -> void:
	var wrong := "event(\"a\", { when = dead(x), run = function(e) end })"
	var entries := ""
	for i in 30000: entries += "a%d = 1, " % i
	var texts := {"8,000 mistakes": (wrong + "\n").repeat(8000), "all on one line": (wrong + " ").repeat(8000), "30,000 entries": "a = number(1, { %s })" % entries,
		"elseif": "event(\"a\", { when = dead(\"x\"), run = function(e) if alive(\"a\") then " + "elseif alive(\"a\") then ".repeat(5000) + "end end })",
		"a long sum": "a = 1" + " + 1".repeat(50000), "a long or": "event(\"a\", { when = dead(\"x\")" + " or dead(\"x\")".repeat(20000) + ", run = function(e) end })",
		"many nots": "a = " + "not ".repeat(50000) + "true", "brackets": "a = " + "(".repeat(50000), "a sum of sums": "a = " + ("(1" + " + 1".repeat(140) + ") + ").repeat(300) + "1",
		"a long text": "a = \"" + "x\\n".repeat(200000) + "\"", "a long name": "a = b" + ".b".repeat(120000), "nothing but signs": "a = " + "- ".repeat(490000)}
	# Seconds on the computer that pace.gd was measured on, and more on a slower one, such as GitHub's with Windows.
	var slowness: float = maxf(load("res://dev/tests/pace.gd").slowness(), 1.0)
	for n in texts:
		var from := Time.get_ticks_msec()
		var got: Dictionary = scripter().read(texts[n])
		var took := Time.get_ticks_msec() - from
		print("  %s: %d ms" % [n, took])
		check(took < 4000 * slowness, "%s took %d ms" % [n, took])
		if n in ["a long name", "nothing but signs"]:
			check(got.found.size() == 1 and got.found[0].text.contains("too long"), "%s: %s" % [n, str(got.found).left(200)])
		if n == "a long text":
			from = Time.get_ticks_msec()
			check(scripter().read(scripter().write(got))["values"].a.start == "x\n".repeat(200000) and Time.get_ticks_msec() - from < 8000 * slowness, "written and read again")
		check(got.found.is_empty() == (n in ["30,000 entries", "a long text"]) and got.found.size() <= 100, "%s: %d mistakes" % [n, got.found.size()])


func test_one_mistake_doesnt_hide_the_next_event() -> void:
	var got: Dictionary = scripter().read("event(\"a\", { when = dead(x), run = function(e) end })\nevent(\"b\", { when = dead(y), run = function(e) end })\nevent(\"c\", { when = dead(\"z\"), run = function(e) wait(1) end })")
	check(got.found.map(func(f): return f.line) == [1, 2], str(got.found))
	check(got.events.keys() == ["c"], str(got.events.keys()))


func test_sums() -> void:
	var x = scripter()
	for good in ["=1", "=waves * 2 + 1", "=math.max(1, men(\"a\"))", "=men(g) > 3 and not alarm", "=men(\"a\") < men_at_start(\"a\") / 2", "=vehicles_at_start(g)", "=way == \"north\"", "=-(a + b) % 3", "=math.random(1, 6)", "=math.abs(-3)"]:
		check(not x.sum(good).is_empty(), "refused: " + good)
	for wrong in ["", "=", "1", "=1 +", "=(1", "=1 2", "={1}", "=nil", "=send(\"a\")", "=math.max(1)", "=math.huge(1)", "=men(1 + 2)", "=men(\"a\", 2)", "=men_at_start()", "=os.exit()", "=a.b", "=1 .. 2", "=" + "(".repeat(300), "=" + "1+".repeat(900) + "1"]:
		check(x.sum(wrong).is_empty(), "accepted: " + wrong.left(40))


func test_random_events_come_back() -> void:
	var texts := []
	var raw := 0
	for i in 2500:
		var e := {"when": a_condition(), "do": some_steps()}
		if dice.randi() % 3 == 0: e["note"] = "hello\nthere"
		if dice.randi() % 3 == 0: e["repeat"] = {"most": 3, "rest": "1:30"}
		if dice.randi() % 5 == 0: e["for"] = something()
		var text: String = scripter(REST).write({"events": {"ev": e}})
		texts.append(text)
		raw += int(text.begins_with("event_json"))
		var got: Dictionary = scripter(REST).read(text)
		if not got.found.is_empty() or not script_file._same(got.events.get("ev"), e):
			check(false, "lost: %s\n%s\n%s" % [JSON.stringify(e), text, got.found])
			return
	check(raw < 1500, "%d of 2500 have no form of their own" % raw)
	for i in 5000:              # damaged texts may only bring complaints
		var t: String = texts[dice.randi() % texts.size()]
		for k in 1 + dice.randi() % 3:
			var at := dice.randi() % maxi(1, t.length())
			t = t.left(at) + ["", "(", "end", "\"", "{", ",", "--", "..", "=", "function"][dice.randi() % 10] + t.substr(at + (dice.randi() % 12 if dice.randi() % 2 else 0))
		scripter(REST).read(t)


func test_lists_of_groups() -> void:
	var text := "event(\"e\", {\n  when = gone(\"trucks\") or men(\"trucks\") <= 3,\n  run = function(e)\n    for _, g in ipairs(groups_in(\"trucks\")) do\n      order(g, \"stop\")\n    end\n  end,\n})\n"
	var got: Dictionary = scripter().read(text)
	check(got.found.is_empty() and got.events.e["do"] == [{"each": {"list": "trucks"}, "as": "g", "do": [{"order": "$g", "do": "stop"}]}], str(got))
	check(scripter().write(got) == text, scripter().write(got))


func test_times_in_blanks_of_own_steps() -> void:
	var text := "event(\"e\", {\n  when = after(5),\n  run = function(e)\n    outer(\"us\", 90)\n    raise_alarm(\"us\", \"more\", \"them\", 20)\n    count(7)\n  end,\n})\n" \
		+ "function outer(who, long)\n  inner(who, long)\n  inner(who, 600)\nend\nfunction inner(who, long)\n  order(who, \"hold\", \"hill\")\n  wait(long)\nend\nfunction count(n)\n  waves = waves + n\nend\nwaves = 0\n"
	var got: Dictionary = scripter().read(text)
	check(got.found.is_empty(), str(got.found))
	check(got.own_steps.outer.blanks == {"who": "group", "long": "time"}, "found through another own step: %s" % got.own_steps.outer.blanks)
	check(got.events.e["do"] == [{"use": "outer", "who": "us", "long": "1:30"}, {"use": "raise_alarm", "who": "us", "other": "more", "enemy": "them", "after": "0:20"}, {"use": "count", "n": 7}], str(got.events.e["do"]))
	check(got.own_steps.outer["do"][1].long == "10:00", str(got.own_steps.outer["do"]))
	var again: String = scripter().write(got)
	check(again.contains("outer(\"us\", 90)") and again.contains("inner(who, 600)") and again.contains("\"them\", 20)"), again)
	var only: String = scripter(got).write({"events": got.events})
	check(only.contains("outer(\"us\", 90)") and scripter(got).read(only).events == got.events, "one event alone: " + only)
	var odd := {"events": {"e": {"when": {"after": "0:05"}, "do": [{"use": "outer", "who": "us", "long": 90}]}}}
	check(script_file._same(scripter(got).read(scripter(got).write(odd)).events, odd.events), "a number that was there stays one")


func test_speed() -> void:
	var mission = JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/examples/last_truck/scenarios/last_truck.json"))
	var many := {}
	while many.size() < 200:
		for n in mission.events:
			many["%s_%d" % [n, many.size()]] = mission.events[n]
	var from := Time.get_ticks_usec()
	var text: String = scripter(mission).write({"events": many})
	var between := Time.get_ticks_usec()
	scripter(mission).read(text)
	var end := Time.get_ticks_usec()
	print("  %d events, %d lines: written in %d ms, read in %d ms" % [many.size(), text.count("\n"), (between - from) / 1000, (end - between) / 1000])
	check(end - from < 2000000, "too slow")


# --- Nonsense

func something(deep := 0):
	match dice.randi() % (9 if deep < 2 else 6):
		0, 1, 2: return ODD[dice.randi() % ODD.size()]
		3: return dice.randi_range(-5, 99)
		4: return dice.randf() * 10
		5: return dice.randi() % 2 == 0
		6: return [something(deep + 1), something(deep + 1)] if dice.randi() % 3 else []
		7: return {ODD[dice.randi() % ODD.size()]: something(deep + 1), "k": something(deep + 1)}
	return {}


func a_condition(deep := 0) -> Dictionary:
	var k := dice.randi() % 10
	if deep < 3 and k < 4:
		if k == 3:
			return {"not": a_condition(deep + 1)}
		return {["all", "any"][k % 2]: range(dice.randi() % 4).map(func(_i): return a_condition(deep + 1))}
	if k == 4:
		return {"is": "=men(\"a\") > waves + 1"}
	if k == 5:
		return {"value": ["waves", "alarm", "zz"][dice.randi() % 3]}.merged({["equals", "at_least", "at_most"][dice.randi() % 3]: something(2)} if dice.randi() % 2 else {})
	return an_entry("conditions")


func an_entry(part: String) -> Dictionary:
	var w: String = words[part].keys()[dice.randi() % words[part].size()]
	var about: Dictionary = words[part][w]
	var out := {w: a_condition(2) if about.takes == "condition" else ([a_condition(2)] if about.takes == "conditions" else something())}
	for f in about.get("with", {}):
		if dice.randi() % 6: out[f] = something()
	for f in about.get("may", {}):
		if dice.randi() % 2: out[f] = something()
	if dice.randi() % 8 == 0: out["odd key"] = something()
	if dice.randi() % 8 == 0: out["note"] = ["one", "two\n\nlines", "  room ", 5, "--[["][dice.randi() % 5]
	if dice.randi() % 9 == 0: out["as"] = "found"
	return out


func a_step(deep: int) -> Dictionary:
	match dice.randi() % (14 if deep < 3 else 8):
		0: return {"nearest": ["a"], "to": "b", "as": "helper"}
		1: return {"set": ["waves", "alarm", "end"][dice.randi() % 3], "to": something()}
		2: return {"add": "waves", "by": something(2)}
		3: return {"use": "fall_back", "who": something(), "to": something()}
		4: return {["return", "break"][dice.randi() % 2]: true}
		5: return [{"mystery": something()}, {"aside": some_steps(2)}, {"let": "left", "to": "=3 - waves"}][dice.randi() % 3]
		8: return {"if": a_condition(), "then": some_steps(deep + 1)}
		9: return {"if": a_condition(), "then": some_steps(deep + 1), "else": some_steps(deep + 1)}
		10: return {"while": a_condition(), "do": some_steps(deep + 1)}
		11: return {"repeat": some_steps(deep + 1), "times": dice.randi() % 5, "as": "i"}
		12: return {"each": [["a", "b"], {"of": "east"}, {"list": "trucks"}][dice.randi() % 3], "as": "g", "do": some_steps(deep + 1)}
		13: return {"repeat": some_steps(deep + 1), "times": 3, "note": "n"}
	return an_entry("steps")


func some_steps(deep := 0) -> Array:
	return range(dice.randi() % 4).map(func(_i): return a_step(deep))
