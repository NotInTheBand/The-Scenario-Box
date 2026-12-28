extends SceneTree
# Is every word in words.json explained in full, and are the recipes of the guide right? Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/words.gd
# How an entry is written is in docs/word-list.md.

const HOME := "res://scenario_box/"
const RECIPES := "res://dev/recipes/"
const HEADINGS := ["Groups", "People", "Places", "Goals", "Players", "Talks", "Switches", "Time", "Together", "People speak", "On the map", "On the way", "Your own steps"]

var words: Dictionary
var reader
var bad := 0
var ran := 0
var catcher := Catcher.new()
var _blank := RegEx.create_from_string("\\{([a-z_]+)(?:\\|[^{}\\[\\]]*)?\\}")


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)                 # a part that can't be loaded stops this function, and then this counts
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	reader = load(HOME + "format/script.gd")
	for m in get_method_list():
		if m.name.begins_with("test_"):
			catcher.errors.clear()
			var before := bad
			call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 or ran == 0 else 0)


func check(right: bool, what: String) -> void:
	ran += 1
	if not right:
		bad += 1
		print("  FAIL: " + what)


func test_every_word_is_explained() -> void:
	for part in ["conditions", "steps"]:
		for n in words[part]:
			var w: Dictionary = words[part][n]
			var at := "%s.%s: " % [part, n]
			var fields: Dictionary = w.get("with", {}).merged(w.get("may", {}))
			for key in ["takes", "says", "fields", "example", "sentence", "under", "menu"] + (["wakes", "sentence_not"] if part == "conditions" else []):
				check(w.has(key) and not str(w[key]).is_empty(), at + "has no \"%s\"" % key)
			check(w.get("under") in HEADINGS, at + "unknown heading")
			_same_names(at + "fields", w.get("fields", {}).keys(), [n] + fields.keys())
			for f in w.get("fields", {}):
				check(str(w.fields[f]).ends_with("."), at + "the text about \"%s\" isn't a sentence" % f)
			for f in fields.merged({n: w.takes}):
				var kind: String = w.takes if f == n else fields[f]
				check(kind.contains("|") or words.kinds.has(kind), at + "the kind \"%s\" isn't explained" % kind)
				if kind in ["number", "percent"]:
					check(w.get("least", {}).has(f) and w.get("most", {}).has(f), at + "\"%s\" needs \"least\" and \"most\"" % f)
			for list in ["usual", "least", "most", "shown"]:
				for f in w.get(list, {}):
					check(f == n or fields.has(f), at + "\"%s\" in \"%s\" isn't a field" % [f, list])
			check(w.get("mistakes", []).size() <= 3 and w.get("mistakes", []).all(func(m): return m.has("wrong") and m.has("right")), at + "mistakes")
			for f in w.get("shown", {}):
				var kind: String = fields.get(f, "")
				if kind.contains("|"):
					_same_names(at + "shown." + f, w.shown[f].keys(), Array(kind.split("|")))


func test_examples_use_only_what_is_there() -> void:
	for part in ["conditions", "steps"]:
		for n in words[part]:
			var w: Dictionary = words[part][n]
			var may: Array = [n] + w.get("with", {}).keys() + w.get("may", {}).keys() + (["as"] if w.has("gives") else [])
			for f in w.example:
				check(f in may or n == "use", "%s: the example has \"%s\"" % [n, f])
			for f in w.get("with", {}):
				check(w.example.has(f), "%s: the example lacks \"%s\"" % [n, f])


func test_sentences() -> void:
	for part in ["conditions", "steps", "orders", "goals"]:
		for n in words[part]:
			var w: Dictionary = words[part][n]
			var about: Dictionary = words.steps.order if part == "orders" else w
			var may: Array = about.get("with", {}).keys() + about.get("may", {}).keys() + ["order" if part == "orders" else n]
			for key in ["sentence", "sentence_not"]:
				var texts: Array = w[key] if w.get(key) is Array else [w.get(key, "")]
				check(not texts.is_empty() and (key != "sentence" or not "" in texts), "%s has no sentence" % n)
				for text: String in texts:
					for hit in _blank.search_all(text):
						check(hit.get_string(1) in may, "%s: \"%s\" isn't a field, in \"%s\"" % [n, hit.get_string(1), text])
					check(text.count("{") == _blank.search_all(text).size() and text.count("[") == text.count("]"), "%s: brackets in \"%s\"" % [n, text])
			for f in w.get("with", {}):
				check(part != "conditions" and words[part][n].has("example") and _is_list_of_steps(w["with"][f]) or str(w.sentence).contains("{" + f), "%s: the sentence leaves out \"%s\"" % [n, f])


func test_orders_and_parts() -> void:
	for n in words.orders:
		var o: Dictionary = words.orders[n]
		for f in o.needs + o.get("may", []):
			check(words.steps.order.may.has(f), "order %s: \"%s\"" % [n, f])
		check(o.has("menu") and o.has("says"), "order " + n)
	for p in words.parts:
		for f in words.parts[p].fields:
			var x: Dictionary = words.parts[p].fields[f]
			check(x.has("kind") and str(x.get("says", "")).ends_with("."), "%s.%s" % [p, f])
	for k in ["protection", "skill", "temper", "sign", "noise", "talking"]:
		check(words.has(k + "s"), "no list for " + k)


func test_the_script_of_each_example() -> void:
	for n in words.steps:
		_there_and_back(n, {"when": {"after": "0:01"}, "do": [words.steps[n].example]})
	for n in words.conditions:
		_there_and_back(n, {"when": words.conditions[n].example, "do": []})
	for n in words.ready.own_steps:
		var own: Dictionary = words.ready.own_steps[n]
		check(own.has("says") and own.has("menu"), n + " is explained")
		var s = _script({})
		var got: Dictionary = s.read(s.write({"own_steps": {n: {"blanks": own.blanks, "do": own["do"]}}}))
		check(got.found.is_empty() and reader._same(got.own_steps.get(n), {"blanks": own.blanks, "do": own["do"]}), "ready.%s, there and back: %s" % [n, got.found])


func test_the_scripts_for_the_page_are_new() -> void:
	var made: Dictionary = load("res://dev/script_examples.gd").made()
	check(JSON.parse_string(FileAccess.get_file_as_string("res://dev/script_examples.json")) == made, "run dev/script_examples.gd, then words_page.py and assistant_guide.py")


# Each recipe is read as it stands in the guide. What uses only words that are built is checked and played as well.
func test_the_recipes() -> void:
	var home := "user://words_test/"         # written anew each time
	var mission: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RECIPES + "mission.json"))
	var files := Array(DirAccess.get_files_at(RECIPES)).filter(func(f): return f.ends_with(".lua"))
	check(files.size() >= 10, "ten recipes")
	for f in files:
		var text := FileAccess.get_file_as_string(RECIPES + f)
		var got: Dictionary = _script(mission.scenario).read(text)
		check(got.found.is_empty(), "%s: %s" % [f, got.found])
		if not got.found.is_empty():
			continue
		check(not got.events.is_empty(), f + " has an event")
		check(not text.contains("json("), f + " is written in full")
		if not _soon(got).is_empty():
			print("        not played yet, needs %s: %s" % [", ".join(_soon(got)), f])
			continue
		var whole: Dictionary = mission.scenario.duplicate(true)
		for part in ["events", "own_steps", "values"]:
			whole[part] = whole.get(part, {}).merged(got[part], true)
		if words.parts.posts.has("soon"):
			whole.erase("posts")
		for n in whole.places.keys():
			if whole.places[n].keys().any(func(k): return words.parts.places.fields.get(k, {}).has("soon")):
				whole.places.erase(n)
		var pack: String = home + f.get_basename() + "/recipes"
		var made := {"mod.json": mission.mod, "pack.json": mission.pack, "scenarios/recipes.json": whole, "text/en.json": mission.text, "dry/all.json": mission.dry}
		for x in made:
			DirAccess.make_dir_recursive_absolute((pack + "/" + x).get_base_dir())
			var file := FileAccess.open(pack + "/" + x, FileAccess.WRITE)
			file.store_string(JSON.stringify(made[x]))
			file.close()
		for what in ["check", "dry"]:
			var out := []
			var code := OS.execute(OS.get_executable_path(), ["--headless", "--no-header", "--path", ProjectSettings.globalize_path("res://"), "--script", "scenario_box/box.gd", "--", what, ProjectSettings.globalize_path(pack)], out, true)
			check(code == 0, "%s, %s: %s" % [f, what, "".join(out).left(1500)])


func _soon(v) -> Array:
	var out := {}
	if v is Dictionary:
		for k in v:
			for part in ["conditions", "steps"]:
				if words[part].get(k, {}) is Dictionary and words[part].get(k, {}).has("soon") and not (part == "steps" and k == "repeat" and not v[k] is Array):
					out[k] = true
			if k == "do" and v[k] is String and words.orders.get(v[k], {}).has("soon"):
				out[v[k]] = true
			for x in _soon(v[k]):
				out[x] = true
	elif v is Array:
		for x in v:
			for y in _soon(x):
				out[y] = true
	return out.keys()


func _script(scenario: Dictionary):
	var s = reader.new()
	s.setup(words)
	s.know(scenario, [])
	return s


func _there_and_back(n: String, event: Dictionary) -> void:
	var known := {"values": {"alarm": {"type": "switch", "start": false}, "waves": {"type": "number", "start": 0}, "lost_posts": {"type": "number", "start": 0}}}
	var text: String = _script(known).write({"events": {"x": event}})
	var got: Dictionary = _script(known).read(text)
	check(got.found.is_empty() and reader._same(got.events.get("x"), event), "%s, there and back: %s\n%s" % [n, got.found, text])


func _is_list_of_steps(kind: String) -> bool:
	return kind in ["steps", "name", "number", "groups"]


func _same_names(what: String, have: Array, want: Array) -> void:
	for n in want:
		check(n in have, "%s lacks \"%s\"" % [what, n])
	for n in have:
		check(n in want, "%s has \"%s\", which doesn't exist" % [what, n])
