extends SceneTree
# Writes the example of each word as a script into dev/script_examples.json, for the word page and the guide.
#   godot --headless --no-header --path . --script dev/script_examples.gd
# Run it after a change to words.json, before words_page.py. dev/tests/words.gd says when it is out of date.

const PLACE := "res://dev/script_examples.json"


func _init() -> void:
	var file := FileAccess.open(PLACE, FileAccess.WRITE)
	file.store_string(JSON.stringify(made(), " ") + "\n")
	file.close()
	quit()


static func made() -> Dictionary:
	var words: Dictionary = load("res://scenario_box/format/reader.gd").read_words("res://scenario_box/format/words.json")
	var out := {"conditions": {}, "steps": {}}
	for part in out:
		for n in words[part]:
			var s = load("res://scenario_box/format/script.gd").new()
			s.setup(words)
			s.know({"values": {"alarm": {"type": "switch", "start": false}, "waves": {"type": "number", "start": 0}, "lost_posts": {"type": "number", "start": 0}},
				"own_steps": {"fall_back": {"blanks": {"who": "group", "to": "place"}, "do": []}}})
			var example: Dictionary = words[part][n].example
			var text: String = s.write({"events": {"x": {"when": example, "do": []} if part == "conditions" else {"when": {"notices": "lookout"}, "do": [example]}}})
			if part == "conditions":
				out[part][n] = text.get_slice("when = ", 1).get_slice(",\n", 0)
			else:
				var lines := text.split("\n")
				var from := 0
				while not lines[from].contains("function("):
					from += 1
				out[part][n] = "\n".join(Array(lines).slice(from + 1).map(func(l): return l.trim_prefix("    "))).get_slice("\n  end,", 0)
	return out
