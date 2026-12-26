extends SceneTree
# Plays the campaign that comes with the mod from its first mission to its end, as dry runs, and hands on what is remembered and
# who has died as the game does. The dry runs of the missions only try one mission each. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/campaign.gd

const HOME := "res://scenario_box/"
const PACK := "res://scenario_box/examples/last_truck"
const CAMPAIGN := "hold_your_fire"
const FILE := "user://campaign_test.json"

# Each is a list of dry runs, one for each mission on the way, and what has to be left at the end.
const WAYS := {
	"everything goes well": {
		"plays": ["bridge_six_more", "wait_for_them", "silence_unseen_tarn_caught", "late_quarry_with_engineers", "voice_all_three", "finale_best_of_everything"],
		"ending": "by_name",
		"remember": {"bridge_blown": false, "engineers": true, "doctor": "with_us", "trucks": 3, "voice": "taken", "column_four": true,
			"maren_awake": true, "truce": false, "guns_silent": true, "fuel_burned": true, "strake_dead": true},
		"gone": [],
		"said": ["reserves", "okell", "maren_knows_him", "tank", "slow", "four", "roll_reyk", "roll_lind", "roll_sima", "roll_maren"],
		"unsaid": ["guns", "false_maren", "roll_no_reyk", "roll_no_sima"],
	},
	"the doctor is left behind and Reyk dies": {
		"plays": ["bridge_reyk_dies", "leave_now", "silence_alarm_tarn_escapes", "school_in_a_hurry", "voice_one_is_enough", "finale_worst_of_everything"],
		"ending": "wrong_voice",
		"remember": {"bridge_blown": true, "engineers": false, "doctor": "rescued", "voice": "free", "maren_awake": false, "truce": false,
			"guns_silent": true, "fuel_burned": false, "strake_dead": false},
		"gone": ["reyk"],
		"said": ["false_maren", "maren_sleeps", "betrayed", "over", "roll_no_reyk", "roll_lind", "roll_no_sima"],
		"unsaid": ["guns", "tank", "slow", "roll_reyk", "roll_sima", "roll_maren", "reyk_down"],
	},
	"the doctor gets her three minutes": {
		"plays": ["bridge_blown", "leave_now", "silence_too_slow", "school_as_agreed", "voice_two", "finale_by_name"],
		"ending": "by_name",
		"remember": {"doctor": "rescued", "voice": "taken", "column_four": false, "maren_awake": true, "truce": true},
		"gone": [],
		"said": ["hauke_stays", "maren_knows_him", "over_hauke", "roll_no_sima"],
		"unsaid": ["four", "both", "over"],
	},
}

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

var catcher := Catcher.new()
var bad := 0
var ran := 0


func _initialize() -> void:
	OS.add_logger(catcher)
	var words: Dictionary = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	var reader = load(HOME + "format/reader.gd").new()
	reader.words_list = words
	check(reader.open(PACK), "the pack can be read")
	# The checker reads the sums. Without it, a condition with a sum means something else than in the game.
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(reader, func(path): return load(HOME + path))
	checker.check()
	for way in WAYS:
		var before := bad
		_play(reader, words, WAYS[way])
		print("%-5s %s" % ["ok" if bad == before else "FAIL", way])
	var before := bad
	_every_ending(reader)
	print("%-5s every ending leads on" % ["ok" if bad == before else "FAIL"])
	DirAccess.remove_absolute(FILE)
	OS.remove_logger(catcher)
	check(catcher.errors.is_empty(), "script errors: " + str(catcher.errors.slice(0, 5)))
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func _campaign() -> RefCounted:
	var c = load(HOME + "format/campaign.gd").new()
	c.load_part = func(path): return load(HOME + path)
	c.file = FILE
	return c


func _play(reader, words: Dictionary, way: Dictionary) -> void:
	DirAccess.remove_absolute(FILE)
	var campaign = _campaign()
	var report := {}
	var step := {}
	for i in way.plays.size():
		var plan: Dictionary = reader._read("dry/%s.json" % way.plays[i])
		var start: Dictionary = campaign.start_of("test", reader, plan.scenario)
		check(i == 0 or not start.is_empty(), "the campaign goes on with %s" % plan.scenario)
		# Only what really happened before counts, not what the dry run says for itself.
		plan.remember = start.get("remember", {})
		plan.gone = start.get("gone", {}).keys()
		var last: bool = i == way.plays.size() - 1
		plan.expect = {}
		if last:
			plan.answers = {"who_both": plan.get("answers", {}).get("who_both", 1), "who_one": plan.get("answers", {}).get("who_one", 1)}
		var dry = load(HOME + "story/dry_run.gd").new()
		report = dry.play(load(HOME + "story/engine.gd").new(), reader.for_play(plan.scenario, "", dry.before(plan)), plan, words, reader.words)
		check(report.ended and report.winner == "west", "%s is won, and it was: %s" % [way.plays[i], report.ending])
		check(report.wrong.is_empty(), "%s: %s" % [way.plays[i], str(report.wrong)])
		var playing := {"scenario": plan.scenario}.merged(start)
		var people := {}
		for p in reader.campaigns[CAMPAIGN].carry.people:
			people[p] = dry.person(p)
		step = campaign.leads(playing, reader, report.ending, true, report.remember, people)
		check(not step.is_empty() and step.to != "retry", "%s leads on" % way.plays[i])
		check(campaign.ended("test", reader, step, report.remember), "it is written down")
	check(step.get("to") == "end", "the campaign is over")
	check(report.ending == way.ending, "it ends with %s, and should with %s" % [report.ending, way.ending])
	for n in way.remember:
		check(str(report.remember.get(n)) == str(way.remember[n]) or report.remember.get(n) == way.remember[n], "%s is %s, and should be %s" % [n, report.remember.get(n), way.remember[n]])
	check(step.get("gone", {}).keys() == way.gone, "gone are %s, and should be %s" % [step.get("gone", {}).keys(), way.gone])
	var told: Array = report.told.map(func(l): return l.text)
	for t in way.said:
		check(told.has("(%s)" % t), "\"%s\" is said in the last mission" % t)
	for t in way.unsaid:
		check(not told.has("(%s)" % t), "\"%s\" isn't said in the last mission" % t)


# Whatever is remembered: a victory goes on or ends the campaign, a defeat is tried again.
func _every_ending(reader) -> void:
	var campaign = _campaign()
	var missions: Dictionary = reader.campaigns[CAMPAIGN].missions
	for m in missions:
		var endings: Dictionary = reader.scenarios[missions[m].scenario].get("endings", {})
		for doctor in ["with_us", "left", "rescued"]:
			for e in endings.keys() + ["won", "lost"]:
				var won: bool = e != "lost" and endings.get(e, {}).get("result", "won") == "won"
				var step: Dictionary = campaign.leads({"scenario": missions[m].scenario}, reader, e, won, {"doctor": doctor})
				check((step.get("to", "retry") != "retry") == won, "%s in %s, doctor %s: %s" % [e, m, doctor, step])
				if m == "radio_silence" and won:
					check(step.to == ("house_call" if doctor == "left" else "three_minutes_late"), "after %s with the doctor %s: %s" % [m, doctor, step.to])
