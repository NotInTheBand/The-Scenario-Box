extends SceneTree
# Tests of the notes that tell a crash from a normal end, of the report, and of what an update of the game switches off:
#   godot --headless --no-header --path . --script dev/tests/care.gd [-- a part of a test's name]
# Any script error counts as a failure.

const HERE := "user://care_test"

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

## A made-up part of the mod and a made-up field.gd.
class Part:
	var field
	var needs := {}
	func missing(_all := false) -> Array: return field.missing(needs)
	func missing_for_looking() -> Array: return []
	func missing_hills() -> Array: return []
	func missing_fords() -> Array: return []
	func missing_fields() -> Array: return []
	func missing_size() -> Array: return []
	func missing_things() -> Array: return []
	func missing_bridges() -> Array: return []

class Field:
	var used := {}
	var scripts := {}
	var asked := 0
	func game(): return self
	func script(path: String): return scripts.get(path)
	func missing(needs := {"a.gd": ["go"]}) -> Array:
		asked += 1
		var out := []
		for path in needs:
			for n in needs[path]:
				used.get_or_add(path, {})[n] = true
				if script(path) == null or not script(path).get_script_method_list().any(func(m): return m.name == n):
					out.append(path + ": " + n)
		return out

class Battle extends Node:
	var field := Field.new()
	var noticing := Part.new()
	var people := Part.new()
	var supplies := Part.new()
	var buildings := Part.new()
	var mines := Part.new()
	var hand := Part.new()
	var reins := Part.new()
	var shades := Part.new()
	var types := Part.new()
	var land := Part.new()
	var maps := Part.new()
	func _init() -> void:
		for part in [noticing, people, supplies, buildings, mines, hand, reins, shades, types, land, maps]:
			part.field = field

class Online extends Node:
	var lobby := Part.new()
	var carrier := {"wire": Part.new()}

var catcher := Catcher.new()
var bad := 0
var ran := 0


func _init() -> void:
	quit(2)                 # a mistake that stops this function counts
	OS.add_logger(catcher)
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
			_clean()
			catcher.errors.clear()
			var before := bad
			call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	_clean()
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 or ran == 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func _clean() -> void:
	for n in DirAccess.get_files_at(HERE) if DirAccess.dir_exists_absolute(HERE) else PackedStringArray():
		DirAccess.remove_absolute(HERE.path_join(n))
	DirAccess.remove_absolute(HERE)


func diary() -> RefCounted:
	var made = load("res://scenario_box/care/diary.gd").new()
	made.folder = HERE
	made.open()
	return made


func test_a_crash_is_told_from_a_normal_end() -> void:
	var d = diary()
	check(d.stopped_in == "", "nothing before the first run")
	d.doing("\"The Last Truck\", loading")
	d.close()
	d = diary()
	check(d.stopped_in == "", "closed in the middle of a battle is no crash")
	d.doing("\"The Last Truck\", loading")
	d.note("a line")
	d.doing("\"The Last Truck\", the battle")
	d.note("the last line")
	d = diary()              # as after a crash: nobody closed it
	check(d.stopped_in == "\"The Last Truck\", the battle", "a crash is noticed, and where: " + d.stopped_in)
	var text: String = d.report([["Defilade", "0.0.0"], ["DefiladeSE", ""]])
	check("the last line" in text and "Defilade: 0.0.0" in text and not "DefiladeSE" in text, "the report has the lines of that run, and leaves out what isn't known")
	d.close()
	d = diary()
	check(d.stopped_in == "" and not "the last line" in d.report([]), "after a normal end it is over")


func test_a_crash_that_has_nothing_to_do_with_us() -> void:
	var d = diary()
	d.doing("the editor")
	d.doing("")
	d.note("a line")
	d = diary()
	check(d.stopped_in == "", "nothing of ours was going on")


func test_the_notes_stay_small() -> void:
	var d = diary()
	for i in 5000:
		d.note("the same")
	d.note("another")
	for i in 3000:
		d.note("line %d\nwith a break and %s" % [i, "x".repeat(2000)])
	d.doing("still noted")
	var lines: Array = d._lines_of(HERE + "/now.txt")
	check(lines.size() < d.MOST_LINES + 5, "%d lines" % lines.size())
	check("(the same 4999 more times)" in lines[1], "a line that comes again is counted")
	check(lines.all(func(l): return l.length() < d.LONGEST + 40), "no line is long")
	check("doing: still noted" in lines.back(), "what is going on is noted all the same")
	check(d.report([]).length() < 90 * 450, "the report can be pasted")


func test_no_tags_in_the_log() -> void:
	var line: String = diary().for_log("\"[img]x[/img]\" from\r\nanother player")
	check(line == "\"(img)x(/img)\" from  another player", "a stranger's title is only text there: " + line)


func test_what_others_put_there() -> void:
	for text in ["", "\n\n\n", "doing: ", "0:00:01  doing: " + "y".repeat(9000), "x".repeat(3000000)]:
		DirAccess.make_dir_recursive_absolute(HERE)
		var f := FileAccess.open(HERE + "/now.txt", FileAccess.WRITE)
		f.store_string(text)
		f.close()
		var d = diary()
		check(d.stopped_in.length() <= d.LONGEST, "a strange file")
		d.close()


func test_no_names_of_people() -> void:
	var script = load("res://scenario_box/care/diary.gd")
	var user := ProjectSettings.globalize_path("user://").trim_suffix("/")
	for given in [["A copy is in C:/Users/Some Body/x.json", "A copy is in <home>/x.json"], ["d:\\users\\somebody\\y", "<home>\\y"],
			["/home/deck/.local/z and /Users/me/a", "<home>/.local/z and <home>/a"], [user + "/z", "<the game's user folder>/z"],
			[user.replace("/", "\\") + "\\z", "<the game's user folder>\\z"], ["map.wall_3: no room at 12/40", "map.wall_3: no room at 12/40"]]:
		var got: String = script.without_names(given[0])
		check(got == given[1], got)


func _made(code: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = code
	s.reload()
	return s


func test_what_an_update_switches_off() -> void:
	var battle := Battle.new()
	var online := Online.new()
	online.lobby.field = battle.field
	online.carrier.wire.field = battle.field
	battle.field.scripts = {"a.gd": _made("func go(_a): pass"), "b.gd": _made("func look(_a, _b := 1): pass")}
	battle.noticing.needs = {"b.gd": ["look"]}
	battle.types.needs = {"b.gd": ["look", "dress"], "c.gd": ["x"]}
	var health = load("res://scenario_box/care/health.gd").new()
	health.setup(battle, online)
	check(health.gone() == {"unit_types": ["b.gd: dress", "c.gd: x"]}, "only what lacks something: %s" % health.gone())
	var asked: int = battle.field.asked
	health.gone()
	check(battle.field.asked == asked, "it looks once")
	check(not health.is_new(), "no warning while there is nothing to compare with")
	var before: String = health.mark()
	battle.field.scripts["b.gd"] = _made("func look(_a): pass\nfunc more(): pass")
	var later = load("res://scenario_box/care/health.gd").new()
	later.setup(battle, online)
	check(later.mark() != before, "a function that takes something else changes the mark")
	battle.field.scripts["b.gd"] = _made("func other(): pass\nfunc look(_a, _b := 2): return 5")
	var same = load("res://scenario_box/care/health.gd").new()
	same.setup(battle, online)
	check(same.mark() == before, "what we don't use, and what goes on inside, doesn't")
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/text/en.json"))
	check(health.PARTS.all(func(p): return words.has("care.part." + p)), "each part has a name for players")
	battle.free()
	online.free()
