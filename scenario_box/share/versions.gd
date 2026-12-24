extends RefCounted
## Version numbers of scenarios and of the Box: 0.9 comes before 0.10, and 1.0 is the same as 1.0.0.
## They are written by strangers, so any text may come here.

const LETTERS := 24


## Whether the text is a version that can be compared: numbers with dots, and perhaps "-beta" or the like behind them.
static func is_good(text) -> bool:
	return text is String and text.length() <= LETTERS and not _numbers(text).is_empty()


## 1 if `a` is newer, -1 if `b` is, 0 if they are the same or nobody can tell.
static func compare(a, b) -> int:
	if not is_good(a) or not is_good(b):
		return 0
	var one := _numbers(a)
	var two := _numbers(b)
	for i in maxi(one.size(), two.size()):
		var x: int = one[i] if i < one.size() else 0
		var y: int = two[i] if i < two.size() else 0
		if x != y:
			return 1 if x > y else -1
	# 1.0-beta comes before 1.0.
	var tests := [a.contains("-"), b.contains("-")]
	return 0 if tests[0] == tests[1] else -1 if tests[0] else 1


## The smallest step after this one: 0.1 -> 0.2, 1.0.9 -> 1.0.10. What can't be read begins at 0.1.
static func next(text) -> String:
	if not is_good(text):
		return "0.1"
	if text.contains("-"):
		return text.get_slice("-", 0)
	var numbers := _numbers(text)
	if numbers.size() == 1:
		numbers.append(0)
	numbers[-1] += 1
	return ".".join(numbers)


## The version of the Box that a pack was made with, if ours is older. Then what seems wrong in it may only be new to us. Otherwise "".
static func newer_box(reader) -> String:
	var made_with = reader.pack.get("needs_box")
	return made_with if compare(made_with, reader.words_list.get("box_version")) > 0 else ""


static func _numbers(text: String) -> Array:
	var out := []
	for part in text.get_slice("-", 0).trim_prefix("v").split("."):
		if part == "" or part.length() > 8 or not part.is_valid_int() or part[0] in ["+", "-"]:
			return []
		out.append(int(part))
	return out if out.size() <= 6 else []
