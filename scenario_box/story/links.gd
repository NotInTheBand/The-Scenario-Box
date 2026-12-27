extends RefCounted
## Finds which event of a mission leads to which: one sets a value that another asks for, or one talks and another waits for
## the end of it. It only reads, and knows no window. Who names whom is in edit/mentions.gd.

const MOST_STEPS := 20000      # looked at in one go. Own steps that use each other would otherwise add up without end
const MOST_LINKS := 5000

var words := {}
var tell: RefCounted        # tell.gd

var _looked := 0


func setup(the_words: Dictionary, the_tell: RefCounted) -> void:
	words = the_words
	tell = the_tell


## Which event leads to which: [{"from", "to", "why", "name"}]. `why` is "value", "event", "stage", "goal", "talk", "group" or "ran", "answer" (a
## question in a talk) or "warned".
func links(scenario: Dictionary) -> Array:
	_looked = 0
	var gives := {}         # "value:alarm" -> [events]
	var events := _part(scenario, "events")
	for n in events:
		if not events[n] is Dictionary:
			continue
		var mine := {}
		_what_steps_do(events[n].get("do"), scenario, mine, {}, 0)
		for key in mine:
			if not gives.has(key):
				gives[key] = []
			gives[key].append(str(n))
	var out := []
	for n in events:
		if not events[n] is Dictionary:
			continue
		var wants := {}
		_what_is_asked(events[n].get("when"), wants, 0)
		if events[n].get("off") is bool and events[n].off:
			wants["event:" + str(n)] = true
		if events[n].get("stage") is String:
			wants["stage:" + events[n].stage] = true
		for key in wants:
			var why: String = key.get_slice(":", 0)
			var name: String = key.substr(why.length() + 1)
			for from in [name] if why == "ran" else gives.get(key, []):
				if from != str(n) and events.has(from):
					if out.size() >= MOST_LINKS:
						return out
					out.append({"from": from, "to": str(n), "why": why, "name": name})
	return out


func _what_steps_do(list: Variant, scenario: Dictionary, into: Dictionary, blanks: Dictionary, deep: int) -> void:
	if not list is Array or deep > 10:
		return
	for step in list:
		_looked += 1
		if _looked > MOST_STEPS:
			return
		if not step is Dictionary:
			continue
		var word: String = tell.word_of(step, "steps")
		var value: Variant = step.get(word)
		if value is String and value.begins_with("$"):
			value = blanks.get(value.substr(1), value)
		if value is String:
			match word:
				"set", "add", "countdown": into["value:" + value] = true
				"start", "finish", "fail", "drop": into["goal:" + value] = true
				"talk":
					into["talk:" + value] = true
					_what_answers_set(_part(scenario, "talks").get(value), into)
				"stage": into["stage:" + value] = true
				"order", "send": into["group:" + value] = true
				"event":
					if step.get("on") is bool and step.on:
						into["event:" + value] = true
				"use":
					var own: Variant = _part(scenario, "own_steps").get(value)
					if own is Dictionary:
						_what_steps_do(own.get("do"), scenario, into, step, deep + 1)
				"warn": into["warned:" + value] = true
		elif word == "warn" and value is Array:
			for one in value:
				into["warned:" + str(one)] = true
		if word == "aside":
			continue
		for key in tell.inside(step):
			_what_steps_do(step.get(key), scenario, into, blanks, deep + 1)


# A talk that ends with a question sets what its answers say.
static func _what_answers_set(talk: Variant, into: Dictionary) -> void:
	var ask: Variant = talk.get("then_ask") if talk is Dictionary else null
	var choices: Variant = ask.get("choices") if ask is Dictionary else null
	for one in choices.slice(0, 20) if choices is Array else []:
		if one is Dictionary and one.get("set") is Dictionary:
			for v in one.set.keys().slice(0, 20):
				into["answer:" + str(v)] = true


func _what_is_asked(c: Variant, into: Dictionary, deep: int) -> void:
	if not c is Dictionary or deep > 12:
		return
	for key in c:
		var value: Variant = c[key]
		if key in ["all", "any"] and value is Array:
			for one in value:
				_what_is_asked(one, into, deep + 1)
		elif key == "not":
			_what_is_asked(value, into, deep + 1)
		elif value is String:
			match key:
				"value", "ran_out":
					into["value:" + value] = true
					into["answer:" + value] = true
				"started", "done", "failed": into["goal:" + value] = true
				"said": into["talk:" + value] = true
				"arrived", "gave_up": into["group:" + value] = true
				"warned": into["warned:" + value] = true
				"since": into["ran:" + value] = true


static func _part(scenario: Dictionary, name: String) -> Dictionary:
	return scenario[name] if scenario.get(name) is Dictionary else {}
