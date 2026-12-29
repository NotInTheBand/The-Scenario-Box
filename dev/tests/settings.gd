extends SceneTree
# Tests of what the player can set (scenario_box/settings.gd). Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/settings.gd

const HOME := "res://scenario_box/"
const FILE := "user://settings_test.json"

var bad := 0


# What the mod asks of DefiladeSE to find a free key.
class Se extends RefCounted:
	var registered_hotkeys := []


class Api extends RefCounted:
	var mod_id := "scenario_box"
	var se := Se.new()
	func get_se() -> Se: return se


func _initialize() -> void:
	var a := fresh()
	check(not a.open(), "without a file everything is as at first")
	for key in a.KNOWN:
		check(a.is_good(key, a.value(key)), "%s begins with something it may be" % key)
	_levels()
	var heard := []
	a.changed.connect(func(key): heard.append(key))
	check(a.put("text_size", 130) and a.put("contrast", true) and a.put("music", 0) and a.put("eye_favourites", ["tank"]), "good values are taken")
	check(heard == ["text_size", "contrast", "music", "eye_favourites"], "and told")
	check(a.put("contrast", true) and heard.size() == 4, "the same value again tells nobody")
	for wrong in [["text_size", 1000], ["text_size", "130"], ["text_size", 130.5], ["contrast", 1], ["music", -1], ["music", 101], ["music", NAN], ["nothing", 1], ["reading", null], ["reading", []], ["eye_favourites", "tank"], ["eye_favourites", [1]], ["eye_favourites", ["x".repeat(61)]]]:
		check(not a.put(wrong[0], wrong[1]), "%s = %s is refused" % wrong)
	var b := fresh()
	check(b.open() and b.value("text_size") == 130 and b.value("text_size") is int and b.value("contrast") and b.value("music") == 0 and b.value("eye_favourites") == ["tank"], "all of it is there next time")
	write('{"text_size": 9999, "contrast": "yes", "calm": true, "music": 1e999, "voices": {"a": 1}, "strange": 1}')
	check(b.open() and b.value("calm") and b.value("text_size") == 100 and not b.value("contrast") and b.value("voices") == 100, "from a damaged file only what is right counts")
	for text in ["", "[1]", "{", "null", "x".repeat(b.MOST + 1)]:
		write(text)
		check(not b.open() and b.value("text_size") == 100, "a file that can't be read is like none")
	b.file = "user://settings_test.json/inside/no.json"
	check(not b.put("calm", true) and b.value("calm"), "what can't be written still holds until the game closes")
	# Every row of the sheet offers only what may be set, and has its words.
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "text/en.json"))
	for row in load(HOME + "screens/options.gd").ROWS:
		check(row.of.all(func(v): return b.is_good(row.key, v)) and b.KNOWN[row.key].first in row.of, "the row for %s" % row.key)
		check(words.has("options." + row.key) and words.has("options.%s.about" % row.key), "the words for %s" % row.key)
	DirAccess.remove_absolute(FILE)
	free_key()
	print("%d failed" % bad)
	quit(mini(bad, 1))


# "Any free" for Gods Eye View: keys that Defilade uses itself come only when nothing else is left.
func free_key() -> void:
	var box = load(HOME + "main.gd").new()
	box.api = Api.new()
	box.settings = load(HOME + "settings.gd").new()
	var got := []
	for i in 6:
		got.append(box._eye_key())
		box.api.se.registered_hotkeys.append({"mod_id": "other", "keycode": OS.find_keycode_from_string(got[-1])})
	check(got == ["F7", "Insert", "F5", "Home", "F10", "F7"], "the free key, one after the other: %s" % [got])
	box.api.se.registered_hotkeys = [{"mod_id": "scenario_box", "keycode": KEY_F7}, "strange", {}]
	check(box._eye_key() == "F7", "our own entry and strange ones take no key")
	box.free()


func fresh() -> RefCounted:
	var made = load(HOME + "settings.gd").new()
	made.file = FILE
	made.writer = load(HOME + "format/writer.gd")
	return made


func write(text: String) -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func check(good: bool, what: String) -> void:
	bad += int(not good)
	print("%-5s %s" % ["ok" if good else "FAIL", what])


# The level of a scenario that names one to begin with.
func _levels() -> void:
	var a := fresh()
	check(a.level_for("", "p/a") == "normal" and a.level_for("easy", "p/a") == "easy", "the one it names, or the one picked last")
	check(a.pick_level("", "p/b", "hard") and a.level_for("", "p/c") == "hard" and a.level_for("easy", "p/a") == "easy", "a pick for the others doesn't change it")
	check(a.pick_level("easy", "p/a", "normal") and a.level_for("easy", "p/a") == "normal" and a.level_for("easy", "p/d") == "easy" and a.value("difficulty") == "hard", "a pick for it stays, and counts only there")
	for i in 320:
		a.pick_level("easy", "many/%d" % i, "hard")
	check(a.value("levels").size() == a.KNOWN.levels.most and a.level_for("easy", "many/319") == "hard" and a.level_for("easy", "p/a") == "easy", "the oldest are forgotten once there are too many")
	for odd in [[], "easy", {"p/a": "easy"}, {"0123456789abcdef": "brutal"}, {"0123456789abcdef": 3}, {3: "easy"}]:
		check(not a.is_good("levels", odd), "not %s" % [odd])
