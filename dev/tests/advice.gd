extends SceneTree
# Tests of screens/editor/advice.gd, which says the checker's findings to makers. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/advice.gd

const HOME := "res://scenario_box/"
const LEAST := 10           # letters in a row

var checks := 0
var wrong := 0


func _init() -> void:
	var advice: RefCounted = load(HOME + "screens/editor/advice.gd").new()
	var text: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "text/en.json"))
	var checker := FileAccess.get_file_as_string(HOME + "format/checker.gd").replace("\\\"", "\"")
	var used := {}
	for one in advice.SAID:
		var key: String = "map.problem." + one[1]
		used[key] = true
		check(text.has(key), "words for " + key)
		# Two of them are put together from pieces in the checker.
		var said: String = one[0].trim_suffix("*")
		check(checker.contains(said) or checker.contains(said.get_slice(": ", 1)), "the checker still says: " + said)
		var names := ["first", "second", "third"]
		var filled := said
		for i in 3:
			var word := filled.find("%s")
			var number := filled.find("%d")
			var at := number if word < 0 or number >= 0 and number < word else word
			if at >= 0:
				filled = filled.left(at) + (names[i] if at == word else str(i + 3)) + filled.substr(at + 2)
		var got: Array = advice.on(filled)
		check(got.size() == 2 and got[0] == one[1], "“%s” is found" % filled)
		if got.is_empty() or not text.has(key):
			continue
		check(not text[key].format(got[1]).contains("{"), "every blank is filled: " + text[key].format(got[1]))
		for hard in ["\"", "event", "seat", "true", "scenario", "checker"]:
			check(not text[key].contains(hard), "no “%s” in: %s" % [hard, text[key]])
	_land(advice, text)
	for key in text:
		if key.begins_with("map.problem."):
			check(used.has(key), "somebody says " + key)
	check(advice.on("Something new.").is_empty(), "a new sentence is left as it is")
	check(advice.on("").is_empty(), "nothing is nothing")
	check(advice.on("There is no place called \"mill\". It can be \"a\" or \"b\".") == ["gone", {"a": "area", "b": "mill"}], "what was chosen and is gone")
	print("%d checks, %d wrong" % [checks, wrong])
	quit(1 if wrong > 0 else 0)


# The same for the land. Some of these sentences are put together from pieces, so a good part of them has to be there.
func _land(advice: RefCounted, text: Dictionary) -> void:
	var checker := FileAccess.get_file_as_string(HOME + "format/map_check.gd").replace("\\\"", "\"")
	var used := {}
	for one in advice.LAND:
		var key: String = "map.land_problem." + one[1]
		used[key] = true
		check(text.has(key), "words for " + key)
		var said: String = one[0].trim_suffix("*")
		var there := false
		for piece in said.replace("%d", "%s").split("%s"):
			for i in maxi(piece.length() - LEAST, 0) + 1:
				there = there or piece.length() >= LEAST and checker.contains(piece.substr(i, LEAST))
		check(there, "the map check still says: " + said)
		var filled := said
		for i in 3:
			for blank in ["%s", "%d"]:
				filled = filled.replace(blank, "7")
		var got: Array = advice.on_land(filled)
		check(got.size() == 2 and got[0] == one[1], "“%s” is found, not %s" % [filled, got])
		if got.is_empty() or not text.has(key):
			continue
		check(not text[key].format(got[1]).contains("{"), "every blank is filled: " + text[key].format(got[1]))
		for hard in ["\"", "event", "seat", "true", "checker"]:
			check(not text[key].contains(hard), "no “%s” in: %s" % [hard, text[key]])
	for key in text:
		if key.begins_with("map.land_problem."):
			check(used.has(key), "somebody says " + key)
	check(advice.on_land("Something new.").is_empty(), "a new sentence about the land is left as it is")


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		wrong += 1
		printerr("WRONG: " + what)
