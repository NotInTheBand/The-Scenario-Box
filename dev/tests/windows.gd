extends SceneTree
# Every window has to show the same story, also one that has no battle of its own. Plays every mission that comes with the mod
# and compares what stands on the screen beside the battle with what stands in other windows: one that is there from the start,
# one that comes in the middle, and one whose line is slow and breaks. By both ways: the lobby's notes (online/story.gd), and
# the boards and news that aren't switched on yet (online/story_battle.gd, story_window.gd, docs/networked-story.md).
# The line between them is made up. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/windows.gd [-- part of a test's or mission's name, or missions]

const HOME := "res://scenario_box/"
const STEP := 0.25
# What stays away on purpose: who gets it, and what only the campaign of the host keeps.
const NOT_SENT := {"": ["to"], "end": ["remember"]}
const LINE_LOST := ["t"]                 # by the notes. The screens do without

var checks := 0
var wrong := 0
var told := {}
var words: Dictionary
var real := false                    # "real" as an argument


func _init() -> void:
	seed(5)
	var args := OS.get_cmdline_user_args()
	real = "real" in args
	args.erase("real")
	var only := "" if args.is_empty() else args[0]
	for m in get_method_list():
		if m.name.begins_with("test_") and (only == "" or m.name.contains(only)):
			call(m.name)
	if only == "missions":
		only = ""
	for folder in packs() if not only.begins_with("test_") else []:
		var reader = load(HOME + "format/reader.gd").new()
		reader.words_list = words_list()
		reader.with_pieces = true
		if not reader.open(folder):
			continue
		var checker = load(HOME + "format/checker.gd").new()
		checker.setup(reader, func(path): return load(HOME + path))
		checker.check()
		for n in reader.scenarios:
			if only == "" or n.contains(only):
				play(n, reader.for_play(n), reader.words)
	print("%d checks, %d wrong" % [checks, wrong])
	quit(1 if wrong > 0 else 0)


func words_list() -> Dictionary:
	if words.is_empty():
		words = load(HOME + "format/reader.gd").new().read_words(HOME + "format/words.json")
	return words


func packs() -> Array:
	var out := ["res://scenario_box/starters", "res://test_scenarios/test_range"]
	for home in ["res://scenario_box/examples", "res://dev/tests"]:
		for n in DirAccess.get_directories_at(home):
			if FileAccess.file_exists("%s/%s/pack.json" % [home, n]):
				out.append("%s/%s" % [home, n])
	return out


func check(good: bool, text: String) -> void:
	checks += 1
	if not good:
		wrong += 1
		if not told.has(text):
			told[text] = true
			print("WRONG: ", text)


func part(path: String): return load(HOME + path)


## The made-up way, or the real one (online/way_*.gd) over a made-up connection.
func new_line():
	if not real:
		return Line_.new()
	var line := Real_.new()
	line.start([part("online/way_line.gd"), part("online/way_battle.gd"), part("online/way_window.gd")])
	return line


## Through JSON, as over any line: whole numbers come back with a point.
static func over_there(x: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(x))


# --- Every mission ----------------------------------------------------------------------------------------------------------------

func play(name: String, s: Dictionary, words_of: Callable) -> void:
	var plan := {"scenario": name, "then": [], "answers": {}}
	var dry = part("story/dry_run.gd").new()
	part("story/play_through.gd").answer_all(s, plan)
	var engine = part("story/engine.gd").new()
	var seats: Array = s.get("seats", {}).keys().slice(0, 3)
	var beside := {}                     # seat -> the screen beside the battle
	for seat in seats:
		beside[seat] = Screen_.new()
	# By notes.
	var notes = part("online/story.gd").new()
	notes.begin(s)
	notes.picture = engine.picture
	notes.seat_of = func(id: int) -> String: return seats[(id - 1) % 100]
	var by_notes := {}
	var in_notes := []
	notes.post = func(id: int, message: Dictionary) -> bool:
		by_notes[id].show(over_there(message).show)
		return true
	# By boards and news. For each seat a quick line, and a slow one that breaks.
	var line = new_line()
	var battle = part("online/story_battle.gd").new()
	battle.way = line
	line.battle = battle
	battle.rules = part("online/story.gd")
	battle.picture = engine.picture
	battle.begin(s)
	var by_boards := {}                 # number -> [screen, story_window, end of the line]
	for i in seats.size():
		in_notes.append(i + 1)
		by_notes[i + 1] = Screen_.new()
	dry.listener = func(message: Dictionary) -> void:
		var clean: Dictionary = over_there(notes.clean(message))
		var raw: Dictionary = over_there(message)
		if message.m != "trouble":
			for key in raw:
				if not key in NOT_SENT[""] and not key in NOT_SENT.get(message.m, []) and (message.m == "mark" or not key in LINE_LOST):
					check(clean.has(key) and clean[key] == raw[key], "%s: \"%s\" loses %s on the way" % [name, message.m, key])
			for seat in seats:
				if notes.is_for(message, seat):
					beside[seat].show(raw)
		notes.pass_on(message)
		battle.pass_on(message)
	dry.begin(engine, s, plan, words, words_of)
	for id in in_notes:
		notes.hear(id, {"m": "answer", "do": "here"})
	for i in seats.size():
		by_boards[i + 1] = window(line, i + 1, {"who": i + 1, "seat": seats[i], "side": s.seats[seats[i]].get("side", "")}, s, 0.1)
		by_boards[i + 11] = window(line, i + 11, {"who": i + 11, "seat": seats[i], "side": s.seats[seats[i]].get("side", "")}, s, 1.5)
	var player = part("story/play_through.gd").new()
	player.setup(dry)
	var steps := 0
	while dry.is_running() and steps < 40000:
		dry.step()
		player.go_on(plan)
		notes.tick_host(STEP, 0.0, in_notes)
		battle.tick(STEP, 0.0)
		line.pass_time(STEP)
		for one in by_boards.values():
			one[1].tick(STEP)
		steps += 1
		if steps % 600 == 0:
			for i in seats.size():
				same(name + ", notes, from the start", beside[seats[i]], by_notes[i + 1])
				var id := 101 + i
				by_notes[id] = Screen_.new()
				in_notes.append(id)
				notes.hear(id, {"m": "answer", "do": "here"})
				notes.tick_host(0.0, 0.0, in_notes)
				same(name + ", notes, came in now", beside[seats[i]], by_notes[id])
				in_notes.erase(id)
				# Somebody new on a line of their own, and out with the one from before.
				var number := 21 + i
				if by_boards.has(number):
					by_boards[number][1].end()
					line.leave(number)
				by_boards[number] = window(line, number, {"who": number, "seat": seats[i], "side": s.seats[seats[i]].get("side", "")}, s, 0.1)
		elif steps % 100 == 37:
			for i in seats.size():
				if line.is_open(i + 11):
					line.cut(i + 11)
				else:
					line.mend(i + 11)
		elif steps % 300 == 260:
			# Let everything arrive, with the battle standing still.
			for i in seats.size():
				if not line.is_open(i + 11):
					line.mend(i + 11)
			settle(line, by_boards)
			for number in by_boards:
				same("%s, boards, %s" % [name, "quick" if number < 10 else "slow" if number < 20 else "came later"], beside[by_boards[number][3]], by_boards[number][0])
	for i in seats.size():
		if not line.is_open(i + 11):
			line.mend(i + 11)
	settle(line, by_boards)
	for i in seats.size():
		same(name + ", notes, at the end", beside[seats[i]], by_notes[i + 1])
	for number in by_boards:
		same(name + ", boards, at the end", beside[by_boards[number][3]], by_boards[number][0])
		by_boards[number][1].end()
	battle.end()
	dry.finish()


func settle(line, all: Dictionary) -> void:
	for i in 40:
		line.battle.tick(STEP, 0.0)
		line.pass_time(STEP)
		for one in all.values():
			one[1].tick(STEP)


func window(line, number: int, who: Dictionary, s: Dictionary, delay: float, leader := false, music := {}) -> Array:
	var w = part("online/story_window.gd").new()
	var screen := Screen_.new()
	w.way = line.come(number, who, delay)
	w.rules = part("online/story.gd")
	w.show.connect(screen.show)
	w.said_before.connect(func(all: Array) -> void: screen.before = all)
	w.refused.connect(func(why: String) -> void: screen.refused.append(why))
	w.own_soldier.connect(func(n: int) -> void: screen.soldier = n)
	if not music.is_empty():
		w.music_so_far = func() -> Dictionary: return music
	w.begin(s, leader)
	return [screen, w, w.way, who.seat]


# A number that goes up by itself may be a second newer for somebody who has just come in: the others hear it once a second.
func same(when: String, a: Screen_, b: Screen_) -> void:
	for p in a.has:
		var good: bool = a.has[p].size() == b.has[p].size()
		for n in a.has[p] if good else {}:
			var one: Dictionary = a.has[p][n]
			var other: Dictionary = b.has[p].get(n, {})
			good = good and one.merged({"have": 0}, true) == other.merged({"have": 0}, true) and absf(float(one.get("have", 0)) - float(other.get("have", 0))) <= 1.01
		check(good, "%s: %s differ:\n   %s\n   %s" % [when, p, str(a.has[p]).left(400), str(b.has[p]).left(400)])


# --- Tests -------------------------------------------------------------------------------------------------------------------------------------

func small() -> Dictionary:
	return {"sides": {"west": {}, "east": {}}, "seats": {"first": {"side": "west"}, "second": {"side": "west"}, "third": {"side": "east"}},
		"goals": {"take": {"text": "Take it"}, "hold": {"text": "Hold it"}}, "people": {"riker": {"name": "Riker"}}}


## [line, story_battle, what the engine heard, the engine's picture]
func a_battle(alone := false) -> Array:
	var line = new_line()
	var battle = part("online/story_battle.gd").new()
	battle.way = line
	line.battle = battle
	battle.rules = part("online/story.gd")
	var picture := []
	battle.picture = func() -> Array: return picture.duplicate(true)
	var heard := []
	battle.to_engine.connect(func(m: Dictionary) -> void: heard.append(m))
	battle.begin(small(), alone)
	return [line, battle, heard, picture]


func ask(n := 1) -> Dictionary:
	return {"m": "ask", "t": 5.0, "to": "west", "ask": n, "text": "Go?", "choices": ["Yes", "No"], "default": 1, "until": 30.0, "seats": ["first"]}


func test_answers() -> void:
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.1)
	var two := window(b[0], 2, {"who": 2, "seat": "second", "side": "west"}, small(), 0.1)
	var foe := window(b[0], 3, {"who": 3, "seat": "third", "side": "east"}, small(), 0.1)
	var all := {1: one, 2: two, 3: foe}
	settle(b[0], all)
	check(b[2] == [{"m": "seat", "seat": "first", "state": "player"}, {"m": "seat", "seat": "second", "state": "player"}, {"m": "seat", "seat": "third", "state": "player"}], "the engine hears who is there: %s" % [b[2]])
	b[2].clear()
	b[1].pass_on(ask())
	settle(b[0], all)
	check(one[0].has.ask.size() == 1 and two[0].has.ask.size() == 1 and foe[0].has.ask.is_empty(), "only one side sees the question")
	two[1].choose(1, 1)
	foe[1].choose(1, 1)
	one[1].choose(1, 3)
	one[1].choose(2, 1)
	settle(b[0], all)
	check(b[2].is_empty() and two[0].refused.size() == 1 and foe[0].refused.size() == 1 and one[0].refused.size() == 2, "nobody answers for others, what isn't there, or a question that isn't open")
	one[1].choose(1, 2)
	settle(b[0], all)
	check(b[2] == [{"m": "answer", "ask": 1, "choice": 2, "seat": "first"}], "an answer arrives with the seat that the battle knows: %s" % [b[2]])
	b[1].pass_on({"m": "answered", "t": 6.0, "to": "west", "ask": 1, "choice": 2, "by": "first"})
	settle(b[0], all)
	check(one[0].has.ask.is_empty() and two[0].has.ask.is_empty(), "the question is closed for both")
	one[1].choose(1, 1)
	settle(b[0], all)
	check(b[2].size() == 1, "too late is too late")
	var late := window(b[0], 4, {"who": 4, "seat": "first", "side": "west"}, small(), 0.1)
	settle(b[0], {4: late})
	check(late[0].before.size() == 1 and late[0].before[0].say == "No" and late[0].before[0].asked == "Go?" and not late[0].before[0].has("to"), "whoever comes later reads what was answered: %s" % [late[0].before])
	var late_foe := window(b[0], 5, {"who": 5, "seat": "third", "side": "east"}, small(), 0.1)
	settle(b[0], {5: late_foe})
	check(late_foe[0].before.is_empty(), "but not what the others said among themselves")


# In a match only one of the two roads carries the story (online/story_road.gd). Notes still say who is there, and what the mode from above says.
func test_one_road_at_a_time() -> void:
	var line = new_line()
	var story = part("online/story.gd").new()
	var road = part("online/story_road.gd").new()
	var notes := []
	var heard := []
	story.post = func(_id: int, message: Dictionary) -> bool:
		notes.append(message.show.m)
		return true
	story.picture = func() -> Array: return [{"m": "goal", "to": "west", "goal": "take", "state": "open", "text": "Take it"}]
	story.more = func(_id: int) -> Array: return [{"m": "eye", "to": "everyone", "on": true, "used": true}]
	story.seat_of = func(_id: int) -> String: return "first"
	story.answer.connect(func(m: Dictionary) -> void: heard.append(["notes", m.state]))
	check(road.setup(part, part("online/story.gd")), "the road has its parts")
	road.story = story
	road.time = func() -> float: return 0.0
	road.to_engine.connect(func(m: Dictionary) -> void: heard.append(["way", m.state]))
	road.battle_begins(line, small())
	check(not story.by_way and road.battle.way == null, "nobody else in the battle, no road")
	story.begin(small())
	story.expected = ["first"]
	road.battle_begins(line, small())
	line.battle = road.battle
	check(road.battle.expected == ["first"] and story.expected.is_empty(), "one of the two waits for who is missing")
	story.hear(1, {"m": "answer", "do": "here"})
	var one := window(line, 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.1)
	var above := window(line, 2, {"who": 2, "seat": "god", "side": ""}, small().merged({"seats": small().seats.merged({"god": {}})}, true), 0.1)
	settle(line, {1: one, 2: above})
	road.pass_on({"m": "card", "t": 1.0, "to": "everyone", "text": "Dawn"})
	story.pass_on({"m": "card", "t": 1.0, "to": "everyone", "text": "Dawn"})
	settle(line, {1: one, 2: above})
	story.tick_host(0.1, 0.0, [1])
	check(one[0].count.get("card") == 1, "the window gets it once")
	check(notes == ["eye"], "the notes only carry what the mode from above says: %s" % [notes])
	check(heard == [["way", "player"]] or heard == [["way", "player"], ["way", "player"]], "the engine hears of a seat by one road: %s" % [heard])
	road.battle_ends()
	story.end()
	check(not story.by_way, "the next match is as usual")
	story.begin(small())
	story.hear(1, {"m": "answer", "do": "here"})
	story.tick_host(0.1, 0.0, [1])
	check(notes == ["eye", "goal", "eye"] and heard[-1] == ["notes", "player"], "then the notes carry all of it: %s" % [notes])
	for w in [one, above]:
		w[1].end()


# Whoever leads from above is on no side and sees what any side sees, but not what is for one role.
func test_from_above() -> void:
	var line = new_line()
	var battle = part("online/story_battle.gd").new()
	battle.way = line
	line.battle = battle
	battle.rules = part("online/story.gd")
	battle.picture = func() -> Array: return []
	var s := small()
	s.seats["god"] = {}
	battle.begin(s)
	var above := window(line, 1, {"who": 1, "seat": "god", "side": ""}, s, 0.1)
	settle(line, {1: above})
	for to in ["west", "east", "first", "everyone"]:
		battle.pass_on({"m": "card", "t": 1.0, "to": to, "text": to})
	battle.pass_on({"m": "goal", "to": "east", "goal": "hold", "state": "open", "text": "Hold it"})
	settle(line, {1: above})
	check(above[0].count.get("card") == 3 and above[0].has.goal.size() == 1, "all sides, but nobody's own: %s" % [above[0].count])
	above[1].end()
	battle.end()


# The line breaks while an answer is on its way: the player can press once more, and the engine counts only the first.
func test_an_answer_that_is_lost() -> void:
	if real:                             # there it only takes longer, see the next one
		return
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.5)
	settle(b[0], {1: one})
	b[1].pass_on(ask())
	b[3].append(ask())
	settle(b[0], {1: one})
	b[2].clear()
	var shown: int = one[0].count.get("ask", 0)
	one[1].choose(1, 1)
	b[0].cut(1)
	settle(b[0], {1: one})
	check(one[0].count.ask == shown + 1 and one[0].refused.size() == 1 and b[2].filter(func(m): return m.m == "answer").is_empty(), "the question can be answered again")
	b[0].mend(1)
	settle(b[0], {1: one})
	check(one[0].has.ask.size() == 1, "it is still there after the break")
	one[1].choose(1, 1)
	settle(b[0], {1: one})
	check(b[2].filter(func(m): return m.m == "answer").size() == 1, "and now the answer arrives")


func test_an_answer_over_a_break() -> void:
	if not real:
		return
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.5)
	b[1].pass_on(ask())
	b[3].append(ask())
	settle(b[0], {1: one})
	one[1].choose(1, 1)
	b[0].cut(1)
	b[0].pass_time(2.0)
	b[0].mend(1)
	settle(b[0], {1: one})
	check(b[2].filter(func(m): return m.m == "answer").size() == 1 and one[0].refused.is_empty(), "a short break only delays an answer: %s %s" % [b[2], one[0].refused])


func test_calls() -> void:
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.1)
	var foe := window(b[0], 3, {"who": 3, "seat": "third", "side": "east"}, small(), 0.1)
	var all := {1: one, 3: foe}
	b[1].pass_on({"m": "call", "t": 1.0, "to": "west", "call": "smoke", "text": "Smoke", "state": "ready"})
	settle(b[0], all)
	b[2].clear()
	foe[1].call_for("smoke")
	one[1].call_for("bombs")
	settle(b[0], all)
	check(b[2].is_empty() and foe[0].refused.size() == 1 and one[0].refused.size() == 1, "only what is offered to somebody can be called")
	one[1].call_for("smoke")
	settle(b[0], all)
	check(b[2] == [{"m": "call", "call": "smoke", "seat": "first"}], "a call arrives")
	b[1].pass_on({"m": "call", "t": 2.0, "to": "west", "call": "smoke", "text": "Smoke", "state": "rests", "until": 60.0})
	settle(b[0], all)
	one[1].call_for("smoke")
	settle(b[0], all)
	check(b[2].size() == 1 and one[0].has.call.smoke.state == "rests", "not while it rests")
	b[1].pass_on({"m": "call", "t": 3.0, "to": "west", "call": "smoke", "state": "gone"})
	settle(b[0], all)
	check(one[0].has.call.is_empty(), "and it goes from the screen")


# A window is out of the battle for a while. What came meanwhile is there, what went is gone, and nothing is there twice.
func test_out_and_in_again() -> void:
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.1)
	var line := {"m": "line", "t": 5.0, "to": "everyone", "talk": "a", "line": 1, "who": "riker", "say": "Go", "seconds": 9.0}
	var song := {"m": "music", "t": 4.0, "to": "everyone", "music": "theme", "fade": 1.0}
	var rain := {"m": "sound", "t": 4.0, "to": "everyone", "sound": "rain", "n": 1, "starts": 4.0, "seed": 1, "loudness": 50.0, "fade": 0.0}
	for m in [{"m": "goal", "t": 1.0, "to": "west", "goal": "take", "state": "open", "text": "Take it"}, {"m": "sign", "who": "riker", "on": true, "to": "west", "soldier": 7}, song, rain, line]:
		b[1].pass_on(m)
	b[3].append_array([{"m": "goal", "t": 6.0, "to": "west", "goal": "take", "state": "open", "text": "Take it"}, song.merged({"gone": 2.0}), rain, line.merged({"gone": 1.0})])
	settle(b[0], {1: one})
	var before: Dictionary = one[0].count.duplicate()
	check(before.get("line") == 1 and before.get("music") == 1 and before.get("sound") == 1 and one[0].has.sign.size() == 1, "all of it is there once: %s" % [before])
	b[2].clear()
	b[0].cut(1)
	b[0].pass_time(0.5)
	b[1].tick(STEP, 6.0)
	b[1].tick(STEP, 20.0)
	check(b[2].is_empty(), "a short break changes nothing for the engine")
	b[1].tick(STEP, 21.5)
	check(b[2] == [{"m": "seat", "seat": "first", "state": "empty"}], "the engine hears that somebody is gone: %s" % [b[2]])
	b[0].mend(1)
	settle(b[0], {1: one})
	check(b[2].back() == {"m": "seat", "seat": "first", "state": "player"}, "and that they are back")
	check(one[0].count.line == 1 and one[0].count.music == 1 and one[0].count.goal == before.goal, "nothing begins anew that goes on: %s" % [one[0].count])
	b[0].cut(1)
	b[3].clear()
	b[1].pass_on({"m": "line_end", "t": 8.0, "to": "everyone", "talk": "a", "line": 1, "cut": false})
	b[1].pass_on({"m": "sound_end", "t": 8.0, "to": "everyone", "sound": "rain", "fade": 0.0})
	b[1].pass_on({"m": "goal", "t": 8.0, "to": "west", "goal": "take", "state": "gone"})
	b[1].pass_on({"m": "goal", "t": 8.0, "to": "west", "goal": "hold", "state": "open", "text": "Hold it"})
	b[1].pass_on({"m": "sign", "who": "riker", "on": false, "to": "west"})
	b[0].mend(1)
	settle(b[0], {1: one})
	check(one[0].has.line.is_empty() and one[0].has.sound.is_empty() and one[0].has.goal.keys() == ["hold"] and one[0].has.sign.is_empty(), "what went meanwhile is gone: %s" % [one[0].has])


# On a slow line a countdown isn't heard number by number, and never late.
func test_a_slow_line_skips_old_numbers() -> void:
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 2.0)
	settle(b[0], {1: one})
	for i in 100:
		b[1].pass_on({"m": "counter", "t": float(i), "to": "west", "counter": "left", "state": "open", "text": "Left", "have": 100 - i, "unit": "seconds"})
		b[0].pass_time(0.05)
	settle(b[0], {1: one})
	check(one[0].has.counter.left.have == 1.0 and one[0].count.counter < 30, "the last number counts, and few came before it: %d" % one[0].count.counter)


func test_signs_for_several() -> void:
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.1)
	var foe := window(b[0], 3, {"who": 3, "seat": "third", "side": "east"}, small(), 0.1)
	b[1].pass_on({"m": "sign", "who": "riker", "on": true, "to": "west", "soldier": 7})
	b[1].pass_on({"m": "sign", "who": "riker", "on": true, "to": "everyone", "soldier": 7})
	settle(b[0], {1: one, 3: foe})
	check(one[0].has.sign.size() == 1 and foe[0].has.sign.size() == 1, "both see it")
	b[1].pass_on({"m": "sign", "who": "riker", "on": false, "to": "everyone"})
	settle(b[0], {1: one, 3: foe})
	check(one[0].has.sign.size() == 1 and foe[0].has.sign.is_empty(), "his own side still does")


# News can be there before the whole picture that they belong behind, and a picture from before a break may come after it.
func test_out_of_order() -> void:
	var line := Late_.new()
	var w = part("online/story_window.gd").new()
	var seen := []
	w.way = line
	w.rules = part("online/story.gd")
	w.show.connect(func(m: Dictionary) -> void: seen.append(m.m))
	w.begin(small())
	var say := func(n: int) -> Dictionary: return {"n": n, "show": {"m": "line", "talk": "a", "line": n, "who": "riker", "say": "Go", "seconds": 1.0}}
	line.news.emit("story.show", say.call(4))
	line.news.emit("story.show", say.call(6))
	line.asked[0].call({"ok": true, "n": 5, "now": [say.call(5).show], "said": []})
	check(seen == ["line", "line"], "what the picture holds already isn't shown again: %s" % [seen])
	line.closed.emit("")
	line.opened.emit()
	line.closed.emit("")
	line.opened.emit()
	line.news.emit("story.show", say.call(9))
	line.asked[1].call({"ok": true, "n": 7, "now": [], "said": []})
	check(seen.size() == 2, "a picture from before the break counts for nothing: %s" % [seen])
	line.asked[2].call({"ok": false, "code": "busy", "why": "x"})
	w.tick(2.5)
	check(line.asked.size() == 4, "it asks once more after a refusal")
	line.asked[3].call({"ok": true, "n": 8, "now": [], "said": []})
	check(seen == ["line", "line", "line_end", "line"], "and goes on from there: %s" % [seen])
	w.end()


# The same by the lobby's notes: words that are on the map already come with a mark that says so.
func test_old_names_by_notes() -> void:
	var notes = part("online/story.gd").new()
	var got := []
	notes.begin(small())
	notes.seat_of = func(_id: int) -> String: return "first"
	notes.post = func(_id: int, message: Dictionary) -> bool:
		got.append(over_there(message).show)
		return true
	notes.picture = func() -> Array: return [{"m": "mark", "t": 2.0, "to": "west", "mark": 1, "text": "The well", "spot": [1, 2, 3]}]
	notes.hear(1, {"m": "answer", "do": "here"})
	notes.tick_host(0.1, 60.0, [1])
	notes.pass_on({"m": "mark", "t": 60.0, "to": "west", "mark": 2, "text": "The gate", "spot": [1, 2, 9]})
	notes.tick_host(0.1, 60.0, [1])
	check(got.size() == 2 and got[0].get("known") == true and got[1].get("t") == 60.0 and not got[1].has("known"), "old names are known, new ones aren't: %s" % [got])


# In a second process: one player, whose campaign goes on from what the battle says.
func test_alone() -> void:
	var b := a_battle(true)
	b[1].own_soldier = func(seat: String) -> int: return 12 if seat == "first" else -1
	var ran := []
	b[1].music_ran.connect(func(so_far: Dictionary) -> void: ran.append(so_far))
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west", "leader": true}, small(), 0.1, true, {"theme": 12.5})
	settle(b[0], {1: one})
	check(one[0].soldier == 12, "a window hears which soldier is its player's, also without a name above him")
	check(ran == [{"theme": 12.5}], "the battle hears how long the briefing's music has run: %s" % [ran])
	b[2].clear()
	b[1].pass_on({"m": "goal", "t": 1.0, "to": "second", "goal": "take", "state": "open", "text": "Take it"})
	b[1].pass_on({"m": "goal", "t": 1.0, "to": "east", "goal": "hold", "state": "open", "text": "Hold it"})
	b[1].pass_on({"m": "trouble", "t": 1.0, "text": "Stopped", "event": "x"})
	one[1].skip("a", 2)
	one[1].set_pace(9.0)
	settle(b[0], {1: one})
	check(one[0].has.goal.keys() == ["take"], "who plays alone has every seat of their side")
	check(one[0].count.get("trouble") == 1, "and hears of trouble")
	check(b[2] == [{"m": "skip", "talk": "a", "line": 2, "seat": "first"}, {"m": "pace", "times": 5.0}], "skips and sets the pace: %s" % [b[2]])
	b[1].pass_on({"m": "end", "t": 9.0, "to": "everyone", "result": "won", "ending": "won", "remember": {"saved": 3}, "warning": "Your war"})
	settle(b[0], {1: one})
	check(one[0].has.end.now.get("remember") == {"saved": 3.0} and one[0].has.end.now.get("warning") == "Your war", "and gets what the campaign keeps")


func test_what_only_the_leader_gets() -> void:
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.1)
	settle(b[0], {1: one})
	b[1].pass_on({"m": "trouble", "t": 1.0, "text": "Stopped", "event": "x"})
	b[1].pass_on({"m": "end", "t": 9.0, "to": "everyone", "result": "won", "ending": "won", "remember": {"saved": 3}})
	one[1].skip("a", 2)
	one[1].set_pace(2.0)
	settle(b[0], {1: one})
	check(not one[0].count.has("trouble") and not one[0].has.end.now.has("remember"), "a friend doesn't get what is the leader's")
	check(b[2].filter(func(m): return m.m in ["skip", "pace"]).is_empty() and one[0].refused.size() == 2, "and can't skip or slow down for everybody")


# After loading a battle the engine tells nothing again by itself.
func test_from_a_save() -> void:
	var b := a_battle()
	b[1].pass_on({"m": "sign", "who": "riker", "on": true, "to": "west", "soldier": 7})
	b[3].append_array([{"m": "goal", "t": 300.0, "to": "west", "goal": "take", "state": "done", "text": "Take it"}, {"m": "mark", "t": 2.0, "to": "west", "mark": 4, "text": "The well", "spot": [1, 2, 3]}, ask(7)])
	b[1].take_said([{"t": 5.0, "who": "riker", "say": "Go", "to": "west"}, {"t": 6.0, "who": "riker", "say": "Secret", "to": "east"}, 7, {"say": 3}])
	b[1].pass_on({"m": "continued", "clock": 300.0, "said": []})
	b[1].expected = ["second"]
	b[1].tick(STEP, 310.0)
	check(b[2].is_empty(), "whoever is expected has time after loading, too")
	b[1].tick(STEP, 331.0)
	check(b[2] == [{"m": "seat", "seat": "second", "state": "empty"}], "but not for ever")
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.1)
	settle(b[0], {1: one})
	check(one[0].has.goal.has("take") and one[0].has.mark.size() == 1 and one[0].has.ask.size() == 1 and one[0].has.sign.size() == 1, "all is there: %s" % [one[0].has])
	check(one[0].before.map(func(x): return x.say) == ["Go"], "and what was said to them: %s" % [one[0].before])
	check(one[0].last.mark.get("known") == true, "words that were on the map before are no news")
	b[1].pass_on({"m": "mark", "t": 340.0, "to": "west", "mark": 5, "text": "The gate", "spot": [1, 2, 9]})
	settle(b[0], {1: one})
	check(not one[0].last.mark.has("known"), "new ones are")


# The other end can be a changed copy of the mod, on both sides.
func test_nonsense() -> void:
	if real:                             # dev/tests/way.gd does that for the way itself
		return
	var b := a_battle()
	var one := window(b[0], 1, {"who": 1, "seat": "first", "side": "west"}, small(), 0.1)
	settle(b[0], {1: one})
	b[1].pass_on(ask())
	b[2].clear()
	var end_: End_ = b[0].ends[1]
	var odd := [null, true, -1, 1e300, "x", "x".repeat(5000), [], [1], {}, {"a": 1}]
	for what in ["story.here", "story.choose", "story.call", "story.skip", "story.pace", "story.", "story.nothing"]:
		for key in ["ask", "choice", "call", "talk", "line", "times", "music"]:
			for x in odd:
				var got := []
				end_.ask(what, {key: x}, func(a: Dictionary) -> void: got.append(a))
				for i in 3:
					b[0].pass_time(1.0)
				check(got.size() == 1 and got[0].has("ok"), "%s with %s %s gets an answer" % [what, key, str(x).left(20)])
	check(b[2].all(func(m): return m.m == "seat"), "and nothing of it reaches the engine: %s" % [b[2].filter(func(m): return m.m != "seat").slice(0, 3)])
	var shown: int = one[0].all
	for x in odd:
		end_.news.emit("story.show", {"n": x, "show": x})
		end_.news.emit("story.show", {"n": 900, "show": x})
		end_.news.emit("story.show", {"n": 900, "show": {"m": x}})
		end_.news.emit("story.show", {"n": 901, "show": {"m": "goal", "goal": "take", "state": "open"}})
		end_.lies["goal take"] = x
		end_.board_changed.emit("story", ["goal take", x])
		end_.lies["goal take"] = {"m": "line", "say": x}
		end_.board_changed.emit("story", ["goal take"])
	check(one[0].all == shown, "nonsense shows nothing")
	for i in 5000:
		end_.lies["goal eye_%d" % i] = {"m": "goal", "goal": "eye_%d" % i, "state": "open", "text": "x"}
	end_.board_changed.emit("story", end_.lies.keys())
	check(one[0].has.goal.size() <= 40, "nobody can fill the screen: %d" % one[0].has.goal.size())


# --- Made up -----------------------------------------------------------------------------------------------------------------------------------------

## The way between one battle and its windows, as in the team's contract.
class Line_:
	var battle                           # story_battle.gd, only so that `settle` finds it
	var ends := {}                       # number -> End_
	var _door: Callable
	var _from: Callable
	func door(_part: String, f: Callable) -> void: _door = f
	func put_board(_name: String, how: Dictionary) -> void: _from = how.from
	func look_soon(_name: String) -> void:
		for e in ends.values(): e.looks = true
	func windows() -> Dictionary:
		var out := {}
		for n in ends:
			if ends[n].is_open: out[n] = ends[n].who
		return out
	func tell(to: int, what: String, with: Dictionary) -> void:
		if ends[to].is_open: ends[to].under_way.append([ends[to].delay, "news", what, JSON.parse_string(JSON.stringify(with))])
	func come(number: int, who: Dictionary, delay: float) -> End_:
		var e := End_.new()
		e.line = self; e.who = {"name": "", "leader": false}.merged(who, true); e.delay = delay
		ends[number] = e
		return e
	func leave(number: int) -> void: ends.erase(number)
	func is_open(number: int) -> bool: return ends[number].is_open
	func cut(number: int) -> void:
		var e: End_ = ends[number]
		e.is_open = false
		e.under_way.clear()
		var lost := e.asked.duplicate()
		e.asked.clear()
		for done in lost: done.call({"ok": false, "code": "lost", "why": "The line broke."})
		e.closed.emit("broke")
	func mend(number: int) -> void:
		ends[number].is_open = true
		ends[number].sent = null
		ends[number].looks = true
		ends[number].opened.emit()
	func pass_time(seconds: float) -> void:
		for number in ends.keys():
			var e: End_ = ends[number]
			if not e.is_open: continue
			e.next -= seconds
			if e.wants and (e.looks or e.next <= 0.0):
				var now: Dictionary = JSON.parse_string(JSON.stringify(_from.call(e.who)))
				e.looks = false
				e.next = 0.25
				if e.sent == null or now != e.sent:
					e.sent = now
					e.under_way.append([e.delay, "board", now])
			for one in e.under_way: one[0] -= seconds
			while not e.under_way.is_empty() and e.under_way[0][0] <= 0.0 and e.is_open:
				e.come_in(e.under_way.pop_front())


class End_:
	signal board_changed(board: String, keys: Array)
	signal news(what: String, with: Dictionary)
	signal opened
	signal closed(why: String)
	var line: Line_
	var who := {}
	var delay := 0.1
	var is_open := true
	var wants := false
	var looks := true
	var next := 0.0
	var sent = null
	var under_way := []
	var asked := []
	var lies := {}
	var _board := {}
	func want(_name: String, on: bool) -> void: wants = on
	func board(_name: String) -> Dictionary: return _board if lies.is_empty() else lies
	func state() -> Dictionary: return {"open": is_open, "slow": false, "delay": delay, "waiting": asked.size()}
	func ask(what: String, with: Dictionary, done: Callable) -> int:
		asked.append(done)
		under_way.append([delay, "ask", what, JSON.parse_string(JSON.stringify(with)), done])
		return 1
	func come_in(one: Array) -> void:
		match one[1]:
			"ask":
				var answer: Dictionary = JSON.parse_string(JSON.stringify(line._door.call(who, one[2], one[3], 1)))
				under_way.append([delay, "answer", answer, one[4]])
			"answer":
				asked.erase(one[3])
				one[3].call(one[2])
			"news":
				news.emit(one[2], one[3])
			"board":
				var keys: Array = (_board.keys() + one[2].keys()).filter(func(k): return _board.get(k) != one[2].get(k))
				var once := {}
				for k in keys: once[k] = true
				_board = one[2]
				board_changed.emit("story", once.keys())


## The real way over a made-up connection, which takes time, breaks and comes back. The same functions as Line_.
class Real_:
	class Wire_:
		var all: Dictionary
		var me := 1
		var works := true
		var delay := 0.1
		var heard := Callable()
		var under_way := []              # [seconds left, from, bytes]
		func open(f: Callable) -> String:
			if works: heard = f
			return "" if works else "There is no match."
		func is_open() -> bool: return works and heard.is_valid()
		func close() -> void: heard = Callable()
		func peers() -> Dictionary:
			if not is_open(): return {}
			if me != 1: return {1: 0} if all[1].works else {}
			var out := {}
			for n in all:
				if n != 1 and all[n].works: out[n] = 1000 + n
			return out
		func send(peer: int, bytes: PackedByteArray, _sure: bool) -> void:
			if is_open() and all.has(peer): all[peer].under_way.append([maxf(delay, all[peer].delay), me, bytes])
		func pass_time(seconds: float) -> void:
			var left := []
			var now := under_way
			under_way = []
			for one in now: one[0] -= seconds
			for one in now:
				if one[0] > 0.0: left.append(one)
				elif is_open(): heard.call(one[1], one[2])
			under_way = left + under_way
	var battle                           # story_battle.gd
	var way
	var scripts := []
	var wires := {}
	var ends := {}
	var people := {}
	func start(s: Array) -> void:
		scripts = s
		way = s[1].new()
		way.line_script = s[0]
		wires[1] = Wire_.new()
		wires[1].all = wires
		wires[1].delay = 0.0
		way.wire = wires[1]
		way.who_is = func(id: int, _own: bool) -> Dictionary: return people.get(id, {})
		way.begin()
	func door(name: String, f: Callable) -> void: way.door(name, f)
	func put_board(name: String, how: Dictionary) -> void: way.put_board(name, how)
	func look_soon(name: String) -> void: way.look_soon(name)
	func windows() -> Dictionary: return way.windows()
	func tell(to, what: String, with: Dictionary) -> void: way.tell(to, what, with)
	func come(number: int, who: Dictionary, delay: float):
		var wire := Wire_.new()
		wire.all = wires; wire.me = number + 1; wire.delay = delay
		wires[number + 1] = wire
		people[1001 + number] = who.duplicate()
		var w = scripts[2].new()
		w.line_script = scripts[0]
		w.wire = wire
		w.begin()
		ends[number] = w
		return w
	func leave(number: int) -> void:
		ends[number].end()
		wires.erase(number + 1)
		ends.erase(number)
	func is_open(number: int) -> bool: return wires[number + 1].works
	func cut(number: int) -> void:
		wires[number + 1].works = false
		wires[number + 1].heard = Callable()
		wires[number + 1].under_way = []
		wires[1].under_way = wires[1].under_way.filter(func(x: Array) -> bool: return x[1] != number + 1)
	func mend(number: int) -> void: wires[number + 1].works = true
	func pass_time(seconds: float) -> void:
		for i in 5:
			for wire in wires.values(): wire.pass_time(seconds / 5.0)
			way.tick(seconds / 5.0)
			for w in ends.values(): w.tick(seconds / 5.0)


## A way whose answers come when the test wants them to.
class Late_:
	signal board_changed(board: String, keys: Array)
	signal news(what: String, with: Dictionary)
	signal opened
	signal closed(why: String)
	var asked := []
	func want(_name: String, _on: bool) -> void: pass
	func board(_name: String) -> Dictionary: return {}
	func state() -> Dictionary: return {"open": true}
	func ask(_what: String, _with: Dictionary, done: Callable) -> int:
		asked.append(done)
		return asked.size()


## What stands on a screen.
class Screen_:
	var has := {"goal": {}, "counter": {}, "call": {}, "mark": {}, "sign": {}, "sound": {}, "line": {}, "ask": {}, "end": {}}
	var count := {}
	var last := {}
	var all := 0
	var before := []
	var refused := []
	var soldier := -1

	func show(m: Dictionary) -> void:
		all += 1
		count[m.m] = count.get(m.m, 0) + 1
		last[m.m] = m
		var one: Dictionary = JSON.parse_string(JSON.stringify(m))
		for key in ["t", "to", "gone", "seconds", "known"] + (["remember"] if not m.has("remember") or m.has("to") else []):
			one.erase(key)
		match m.m:
			"goal", "counter", "call":
				if m.get("state") == "gone":
					has[m.m].erase(m[m.m])
				else:
					has[m.m][m[m.m]] = one
			"mark":
				has.mark[int(m.mark)] = one
			"sign":
				if m.on: has.sign[m.who] = one
				else: has.sign.erase(m.who)
			"line":
				has.line = {"now": one}
			"line_end":
				has.line = {}
			"ask":
				has.ask = {"now": one}
			"answered":
				has.ask = {}
			"sound":
				if m.has("n"): has.sound[int(m.n)] = {"sound": m.sound}
			"sound_end":
				for n in has.sound.keys():
					if (not m.has("n") or int(m.n) == n) and m.get("sound", "") in ["", has.sound[n].sound]: has.sound.erase(n)
			"end":
				has.end = {"now": one}
