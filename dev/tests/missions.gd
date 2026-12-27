extends SceneTree
# What people say in the missions that come with the mod has to fit what happened. The dry runs in the packs try how a mission ends;
# this looks at the lines on the way there. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/missions.gd

const HOME := "res://scenario_box/"

# `never_after` has pairs: once the first line was told, no later one may begin with the second.
const CASES := {
	"nobody is seen before the station falls": {
		"pack": "last_truck", "dry": "silence_unseen_tarn_caught",
		"said": ["(silent)"], "unsaid": ["(alarm)"],
	},
	"somebody is seen, and they say so": {
		"pack": "last_truck", "dry": "silence_alarm_tarn_escapes",
		"said": ["(alarm)", "(silent)"], "unsaid": [],
	},
	"the last attack ends when it is beaten": {
		"pack": "last_truck", "dry": "finale_beaten_early",
		"said": ["(over)"], "unsaid": [],
		"never_after": [["(over)", "last_car is led by: ai"], ["(over)", "last_tank is led by: ai"]],
	},
	"a depot falls, and comes back later": {
		"pack": "side_by_side", "dry": "loads_depot_taken_back",
		"said": ["(north_lost)"], "unsaid": ["(north_empty)"],
	},
	"nobody loads a carrier that is gone": {
		"pack": "cold_engine", "dry": "carrier_lost_before_loading",
		"said": ["(carrier_lost)"], "unsaid": ["(loaded)"],
	},
	"nobody talks of the evening once the village is clear": {
		"pack": "small_battles", "dry": "convoy_trucks_stand",
		"said": ["(clear)"], "unsaid": ["(evening)"],
	},
	"nobody says that they were found when the player said when": {
		"pack": "small_battles", "dry": "ambush_now_early",
		"said": ["(now)", "(sprung)"], "unsaid": ["(found)"],
	},
}

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

var catcher := Catcher.new()
var bad := 0


func _initialize() -> void:
	OS.add_logger(catcher)
	var words: Dictionary = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	for title in CASES:
		var before := bad
		_try(CASES[title], words)
		print("%-5s %s" % ["ok" if bad == before else "FAIL", title])
	for e in catcher.errors:
		check(false, e)
	OS.remove_logger(catcher)
	print("%d missions looked at, %d mistakes" % [CASES.size(), bad])
	quit(1 if bad else 0)


func _try(case: Dictionary, words: Dictionary) -> void:
	var reader = load(HOME + "format/reader.gd").new()
	reader.words_list = words
	check(reader.open(HOME + "examples/" + case.pack), "the pack can be read")
	# The checker reads the sums. Without it, a condition with a sum means something else.
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(reader, func(path): return load(HOME + path))
	checker.check()
	var plan: Dictionary = reader._read("dry/%s.json" % case.dry)
	var dry = load(HOME + "story/dry_run.gd").new()
	var report: Dictionary = dry.play(load(HOME + "story/engine.gd").new(), reader.for_play(plan.scenario, "", dry.before(plan)), plan, words, reader.words)
	var told: Array = report.told.map(func(l): return l.text)
	if "--show" in OS.get_cmdline_user_args():
		print("\n".join(report.told.map(func(l): return "  %s %s" % [l.t if l.has("t") else "", l.text])))
	for t in case.said:
		check(told.has(t), "%s is told" % t)
	for t in case.unsaid:
		check(not told.has(t), "%s isn't told" % t)
	for pair in case.get("never_after", []):
		var at := told.find(pair[0])
		check(at >= 0, "%s is told" % pair[0])
		check(at < 0 or not told.slice(at).any(func(t): return t.begins_with(pair[1])), "nothing like \"%s\" after %s" % [pair[1], pair[0]])


func check(good: bool, what: String) -> void:
	if not good:
		bad += 1
		print("      wrong: %s" % what)
