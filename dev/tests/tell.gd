extends SceneTree
# Tests of story/tell.gd, which says triggers as sentences, and story/links.gd, which finds what leads to what. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/tell.gd

const HOME := "res://scenario_box/"
# Shapes that a scenario from a stranger may have anywhere
const ODD := [null, true, 5, -1.5, "", "x", "$who", "=waves", [], {}, [[]], [{}], {"all": [{"any": 5}]}, {"set": {}}, [5, "a", null]]

var words: Dictionary
var tell: RefCounted
var links: RefCounted
var checks := 0
var wrong := 0


func _init() -> void:
	words = JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json"))
	tell = load(HOME + "story/tell.gd").new()
	tell.setup(words)
	links = load(HOME + "story/links.gd").new()
	links.setup(words, tell)
	test_sentences()
	test_every_word()
	test_not_built()
	test_links()
	test_many_links()
	test_damaged()
	print("%d checks, %d wrong" % [checks, wrong])
	quit(1 if wrong > 0 else 0)


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		wrong += 1
		printerr("WRONG: " + what)


func same(got: Variant, wanted: Variant) -> void:
	check(got == wanted, "\"%s\" instead of \"%s\"" % [got, wanted])


func test_sentences() -> void:
	var when := func(entry: Variant) -> String: return tell.plain(tell.condition(entry, "when"))
	var then := func(entry: Variant) -> String: return tell.plain(tell.step(entry, "do.0"))
	same(when.call({"dead": "riker"}), "riker is dead")
	same(when.call({"not": {"dead": "riker"}}), "riker isn't dead")
	same(when.call({"value": "waves", "at_least": 2}), "waves is at least 2")
	same(when.call({"not": {"value": "waves", "at_least": 2}}), "waves is less than 2")
	same(when.call({"value": "alarm"}), "alarm is on")
	same(when.call({"men": "patrol", "at_most": 6}), "patrol has at most 6 men")
	same(then.call({"order": "patrol", "do": "attack", "place": "bridge"}), "order patrol to attack bridge")
	# What an order asks for and what isn't said yet are blanks as well.
	same(then.call({"add": "waves", "by": -1}), "change waves by -1")
	same(then.call({"show": "waves", "text": "Left", "like": "time"}), "show waves with the words Left, in minutes and seconds")
	var bits: Array = tell.step({"order": "patrol", "do": "attack"}, "do.0").bits.filter(func(b: Dictionary) -> bool: return b.has("spot"))
	same(bits.map(func(b: Dictionary) -> String: return b.spot), ["do.0.order", "do.0.do", "do.0.place"])
	check(bits[-1].value == null, "a missing place is empty")


# What isn't built is never offered, but shown where somebody wrote it all the same.
func test_not_built() -> void:
	for part in ["conditions", "steps"]:
		for word in words[part]:
			for key in words[part][word].get("soon_fields", []):
				check(not tell.fields(word, part).has(key), "%s offers %s, which isn't built" % [word, key])
				check(tell.fields(word, part, {word: "x", key: true}).has(key), "%s hides %s, which is there" % [word, key])


# Each example of the word list is said without a gap, a bracket or two spaces.
func test_every_word() -> void:
	for part in ["conditions", "steps"]:
		for word in words[part]:
			var known: Dictionary = words[part][word]
			var entry: Variant = known.get("example")
			if not entry is Dictionary or not entry.has(word):
				continue
			var told: Dictionary = tell.condition(entry, "when") if part == "conditions" else tell.step(entry, "do.0")
			var text: String = tell.plain(told)
			check(text != "" and not text.contains("{") and not text.contains("[") and not text.contains("  "), "%s: \"%s\"" % [word, text])
			for bit in told.bits:
				check(bit.has("text") or bit.has("spot"), "%s: a bit without anything" % word)


func test_links() -> void:
	var found: Array = links.links({"events": {
		"a": {"when": {"dead": "riker"}, "do": [{"if": {"dead": "x"}, "then": [{"set": "alarm", "to": true}]}, {"talk": "hello"}]},
		"b": {"when": {"all": [{"value": "alarm"}, {"gone": "patrol"}]}, "do": [{"event": "c", "on": true}]},
		"c": {"off": true, "when": {"after": "0:10", "since": "a"}, "do": []},
	}})
	var said := found.map(func(l: Dictionary) -> String: return "%s %s %s" % [l.from, l.to, l.why])
	said.sort()
	same(said, ["a b value", "a c ran", "b c event"])
	# A question in a talk leads to whoever asks about its answer.
	found = links.links({"talks": {"plea": {"lines": [], "then_ask": {"choices": [{"say": "Yes", "set": {"mercy": true}}, {"say": "No"}]}}},
		"events": {"a": {"do": [{"talk": "plea"}]}, "b": {"when": {"value": "mercy"}, "do": []}}})
	same(found.map(func(l: Dictionary) -> String: return "%s %s %s %s" % [l.from, l.to, l.why, l.name]), ["a b answer mercy"])


# Own steps that use the next one several times add up to millions of steps.
func test_many_links() -> void:
	var own := {"s9": {"do": [{"set": "alarm", "to": true}]}}
	for i in 9:
		own["s%d" % i] = {"do": range(6).map(func(_k: int) -> Dictionary: return {"use": "s%d" % (i + 1)})}
	var before := Time.get_ticks_msec()
	links.links({"own_steps": own, "events": {"a": {"when": {"value": "alarm"}, "do": [{"use": "s0"}]}}})
	check(Time.get_ticks_msec() - before < 3000, "own steps inside of own steps don't take forever")


# Nothing in a file from a stranger may stop it. An error in a script stops this function, so the last check wouldn't count.
func test_damaged() -> void:
	var before := checks
	var tried := 0
	for part in ["conditions", "steps"]:
		for word in words[part]:
			var known: Dictionary = words[part][word]
			for field in [word] + known.get("with", {}).keys() + known.get("may", {}).keys():
				for odd in ODD:
					var entry: Dictionary = known.example.duplicate(true) if known.get("example") is Dictionary else {word: "x"}
					entry[field] = odd
					var told: Dictionary = tell.condition(entry, "when") if part == "conditions" else tell.step(entry, "do.0")
					tell.plain(told)
					var event := {"when": entry, "do": [entry]}
					tell.event(event)
					links.links({"events": {"a": event, "b": event}, "own_steps": {"x": odd}})
					tried += 1
	check(tried > 1000 and checks == before, "all damaged entries were tried")
