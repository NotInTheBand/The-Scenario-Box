extends SceneTree
# Tests what can be recorded and which clip belongs to which line, and cutting one long recording into lines:
#   godot --headless --no-header --path . --script dev/tests/lines.gd [-- part of a test's name]
# None of this needs the game or a voice: the sounds are tones as long as a line would take.

const HOME := "res://scenario_box/"
const TEXTS := ["The road is watched. Keep your heads down.", "Copy.", "How many do you see?", "Two trucks and a dozen men, maybe more behind the barn. They haven't seen us yet.",
	"Then we wait for dark.", "And if they move before that?", "Then you let them pass, and you tell me which way they went.", "Understood. Out."]

var lines_gd: GDScript = load(HOME + "edit/lines.gd")
var cut: GDScript = load(HOME + "format/cut.gd")
var clips_gd: GDScript = load(HOME + "edit/which_clip.gd")
var files_gd: GDScript = load(HOME + "screens/editor/files.gd")
var ran := 0
var bad := 0


func _init() -> void:
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
			var before := bad
			call(m.name)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func same(a: Variant, b: Variant, what: String) -> void:
	check(a == b, "%s: %s, and should be %s" % [what, str(a), str(b)])


func made() -> RefCounted:
	var out: RefCounted = lines_gd.new()
	out.setup(func(text: String) -> String: return {"@a": "From the list of texts."}.get(text, text), files_gd.media_name)
	return out


func test_every_line_has_a_name() -> void:
	var s := {"talks": {"road": {"lines": [{"who": "hale", "say": TEXTS[0]}, {"say": ""}, {"who": "orlov", "say": "@a", "voice": "media/x.ogg"}]}},
		"briefing": [{"show": "map"}, {"say": "Listen."}], "endings": {"won": {"result": "won", "text": "Well done."}, "lost": {"result": "lost"}}}
	var all: Array = made().lines(s)
	same(all.map(func(l: Dictionary) -> String: return lines_gd.file_of(l)), ["road_1_the_road_is_watched", "road_3_from_the_list_of", "briefing_1_listen", "ending_won_well_done"], "names")
	for l in all:
		same(lines_gd.line_for(lines_gd.file_of(l), all), l, "finds itself")
	same(lines_gd.line_for("road_1_the_road_is_watched_2", all), all[0], "a second file of that name")
	same(lines_gd.line_for("road_4_the_road_is_watched_1", all), all[0], "also after the lines have moved")
	same(lines_gd.line_for("road_1_1", all), {}, "but a number alone has to be the right one")
	for damaged in [{}, {"talks": 3, "briefing": "x", "endings": []}, {"talks": {"a": 1, "b": {"lines": {}}, "c": {"lines": [1, null, {"say": 4}]}}, "briefing": [2], "endings": {"x": 2}}]:
		same(made().lines(damaged), [], "nothing in a damaged one")


func test_changed_lines_are_noticed() -> void:
	var l := {"voice": "media/a.ogg", "text": "Hold the bridge!"}
	var said := {"media/a.ogg": "Hold the bridge."}
	same(lines_gd.state(l, said), "there", "another sign at the end isn't heard")
	same(lines_gd.state(l.merged({"text": "[shouting] Hold the bridge"}, true), said), "there", "neither is a direction")
	same(lines_gd.state(l.merged({"text": "Hold the ford."}, true), said), "changed", "another word is")
	same(lines_gd.state(l, {}), "there", "one that came some other way is believed")
	same(lines_gd.state(l.merged({"voice": null}, true), said), "missing", "none")
	same(lines_gd.noted({"desk": {"voices": {"said": 4, "names": {"hale": "George", "x": 3}}}}), {"said": {}, "who": {}, "names": {"hale": "George"}}, "damaged notes")
	same(lines_gd.state(l.merged({"was": "hale"}, true), said), "changed", "somebody else says it now")
	check(lines_gd.has_values("Only {left} of you?") and not lines_gd.has_values("No {} here"), "numbers of the battle")
	same(lines_gd.spoken("[whispers] Go <break time=\"1s\" /> now [no end"), "Go now [no end", "directions aren't spoken")


func test_lines_that_need_no_clip() -> void:
	var talking_of: Callable = load(HOME + "format/reader.gd").talking_of
	var s := {"people": {"robot": {"talking": "noises"}, "hale": {}}, "talks": {"road": {"lines": [{"who": "hale", "say": "Now."}, {"who": "robot", "say": "Beep.", "voice": "media/beep.mp3"},
		{"who": "robot", "say": "I can speak.", "talking": "voices"}, {"who": "hale", "say": "...", "talking": "text"}, {"who": "hale", "say": "Later.", "talking": "mixed"}]}}, "endings": {"won": {"text": "Home."}}}
	var reads: RefCounted = lines_gd.new()
	reads.setup(func(text: String) -> String: return text, files_gd.media_name, func(line: Dictionary) -> String: return talking_of.call(line, s.people.get(line.get("who")), s))
	var some: Array = reads.lines(s)
	same(some.map(func(l: Dictionary) -> String: return lines_gd.state(l, {})), ["missing", "quiet", "missing", "quiet", "missing", "missing"], "noises and plain text need no clip")
	var c := _clips({}, some)
	c.with_done = true
	c.take([_clip("1.mp3", 0.5), _clip("2.mp3", 1.0)])
	check(not c.rows.any(func(r: Dictionary) -> bool: return r.line.state == "quiet"), "and get none")


func test_out_for_a_program() -> void:
	var all := range(200).map(func(i: int) -> Dictionary: return {"text": TEXTS[i % TEXTS.size()], "by": "shout" if i == 1 else "near"})
	for kind in lines_gd.FOR:
		var got: Array = lines_gd.for_program(all, kind)
		check(got.size() > 1 and got.all(func(p: Dictionary) -> bool: return p.text.length() <= 5000 and p.lines.size() <= lines_gd.FOR[kind].lines), kind + ": never more than fits")
		same(got.reduce(func(sum: Array, p: Dictionary) -> Array: return sum + p.lines, []), all, kind + ": each line once, in order")
		same(got.map(func(p: Dictionary) -> String: return lines_gd.spoken(p.text)), got.map(func(p: Dictionary) -> String: return " ".join(p.lines.map(func(l: Dictionary) -> String: return l.text))), kind + ": nothing else is spoken")
	var tags: String = lines_gd.for_program(all.slice(0, 3), "tags")[0].text
	check(tags.count("[long pause]") == 2 and tags.contains("[shouting] Copy."), "pauses in between, and who shouts")
	same(lines_gd.table(["a", "b"], [["=1+1", "x\ty\nz"]]), "a\tb\n'=1+1\tx y z", "a table for a sheet")
	same(lines_gd.table(["a"], [["say \"go\", now"]], ","), "\"a\"\n\"say \"\"go\"\", now\"", "and with commas")


func test_names_of_downloads() -> void:
	same(lines_gd.from_name("C:/x/ElevenLabs_2026-12-27T18_41_14_George_pre_sp100_s50_sb75_se0_b_m2.mp3"), {"at": "20261227184114", "voice": "George"}, "usual")
	same(lines_gd.from_name("ElevenLabs_2026-12-27T18_41_14_Old Sergeant Bill_pvc_s50_sb75_v3 (1).mp3").voice, "Old Sergeant Bill", "with spaces")
	same(lines_gd.from_name("elevenlabs_2026_12_27t18_41_14_george_pre_s50.mp3"), {"at": "20261227184114", "voice": "george"}, "already made plain")
	same(lines_gd.from_name("clip.mp3"), {"at": "", "voice": ""}, "somebody else's")
	same(lines_gd.in_order(["ElevenLabs_2026-12-27T18_50_00_A_pre.mp3", "ElevenLabs_2026-12-27T09_41_14_Z_pre (1).mp3", "ElevenLabs_2026-12-27T09_41_14_Z_pre.mp3"]).map(func(f: String) -> String: return f.substr(22, 5) + f.right(6)),
		["09_41re.mp3", "09_41 (1).mp3", "18_50re.mp3"].map(func(t: String) -> String: return t.left(5) + t.right(6)), "by the hour")
	same(lines_gd.in_order(["10.wav", "2.wav", "1.wav"]), ["1.wav", "2.wav", "10.wav"], "by number")


func test_pairs_by_order_and_length() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var right := 0
	var all := 0
	for turn in 60:
		var speed := rng.randf_range(10.0, 20.0)
		var long := TEXTS.map(func(t: String) -> float: return lines_gd.seconds_for(t, speed) * rng.randf_range(0.85, 1.2))
		same(lines_gd.pair(long, TEXTS), range(TEXTS.size()), "all there, in order")
		var gone := rng.randi_range(0, TEXTS.size() - 1)
		var fewer := long.duplicate()
		fewer.remove_at(gone)
		var want := range(TEXTS.size())
		want.erase(gone)
		var got: Array = lines_gd.pair(fewer, TEXTS)
		all += want.size()
		right += range(want.size()).filter(func(i: int) -> bool: return got[i] == want[i]).size()
	print("        with one clip missing %d of %d still find their line" % [right, all])
	check(right > all * 0.85, "most still find their line when one is missing")
	same(lines_gd.pair([], TEXTS), [], "no clips")
	same(lines_gd.pair([1.0], []), [-1], "no lines")
	var from := Time.get_ticks_msec()
	var many := range(400).map(func(i: int) -> String: return TEXTS[i % TEXTS.size()])
	same(lines_gd.pair(many.map(func(t: String) -> float: return lines_gd.seconds_for(t)), many).size(), 400, "many")
	print("        400 clips on 400 lines take %d ms" % (Time.get_ticks_msec() - from))


# A voice for a computer without one: loud for as long as each part of a line would take, with short pauses after commas and full stops.
func _spoken(texts: Array, rng: RandomNumberGenerator, between := 0.8, speed := 15.0, noise := 0.002) -> Dictionary:
	var loud := PackedFloat32Array()
	var truth := []
	var quiet := func(seconds: float) -> void:
		for i in int(seconds * 100):
			loud.append(rng.randf_range(0.0, noise))
	quiet.call(0.3)
	for n in texts.size():
		var from := loud.size() / 100.0
		var part := ""
		var parts := []
		for c in texts[n]:
			part += c
			if c in ".,?!":
				parts.append(part)
				part = ""
		for p in parts.size():
			for i in int(parts[p].length() / speed * 100 * (rng.randf_range(0.9, 1.1) if parts[p] == "Long pause." else rng.randf_range(0.8, 1.25))):
				loud.append(rng.randf_range(0.1, 0.9) if i % 23 > 3 else 0.03)
			if p < parts.size() - 1:
				quiet.call(rng.randf_range(0.15, 0.5))
		truth.append([from, loud.size() / 100.0])
		quiet.call(between * rng.randf_range(0.6, 1.4) if n < texts.size() - 1 else 0.4)
	return {"loud": loud, "truth": truth}


func test_one_long_recording() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for one in [[0.9, 15.0, 0.002], [1.5, 12.0, 0.03], [0.55, 18.0, 0.002], [0.45, 14.0, 0.01]]:
		var right := 0
		var all := 0
		for turn in 40:
			var texts := range(12).map(func(_i: int) -> String: return TEXTS[rng.randi() % TEXTS.size()])
			var made_: Dictionary = _spoken(texts, rng, one[0], one[1], one[2])
			var got: Array = cut.pieces(made_.loud, texts.map(func(t: String) -> float: return lines_gd.seconds_for(t)))
			all += texts.size()
			if got.size() == texts.size():
				right += range(texts.size()).filter(func(i: int) -> bool: return absf(got[i][0] - made_.truth[i][0]) < 0.1 and absf(got[i][1] - made_.truth[i][1]) < 0.1).size()
		print("        about %.2f s between lines: %d of %d cut where they should be" % [one[0], right, all])
		check(right >= all * (0.99 if one[0] > 0.8 else 0.85), "cuts with %.2f s between lines" % one[0])
	# A fan or a street outside: a noise that swells and fades from moment to moment, up to about 20 dB below the voice.
	for loud in [0.003, 0.01, 0.03]:
		var right := 0
		for turn in 20:
			var texts := range(12).map(func(_i: int) -> String: return TEXTS[rng.randi() % TEXTS.size()])
			var made_: Dictionary = _spoken(texts, rng, 0.9, 15.0, 0.0)
			for i in made_.loud.size():
				made_.loud[i] += loud * exp(rng.randfn(0.0, 0.4))
			var got: Array = cut.pieces(made_.loud, texts.map(func(t: String) -> float: return lines_gd.seconds_for(t)))
			right += range(got.size()).filter(func(i: int) -> bool: return absf(got[i][0] - made_.truth[i][0]) < 0.1 and absf(got[i][1] - made_.truth[i][1]) < 0.1).size()
		print("        a room as loud as %.3f: %d of 240 cut where they should be" % [loud, right])
		check(right >= 235, "cuts in a room as loud as %.3f" % loud)
	same(cut.pieces(_spoken(["Copy."], rng).loud, [0.5, 0.5, 0.5]), [], "too few pauses")
	same(cut.pieces(PackedFloat32Array(), [1.0]), [], "nothing at all")
	var silent := PackedFloat32Array()
	silent.resize(500)
	same(cut.pieces(silent, [1.0, 1.0]), [], "only silence")
	var from := Time.get_ticks_msec()
	var texts := range(200).map(func(i: int) -> String: return TEXTS[i % TEXTS.size()])
	var much: Dictionary = _spoken(texts, rng)
	same(cut.pieces(much.loud, texts.map(func(t: String) -> float: return lines_gd.seconds_for(t))).size(), 200, "a long evening in the studio")
	print("        200 lines in %d s of sound take %d ms" % [much.loud.size() / 100, Time.get_ticks_msec() - from])


# --- Clips and lines together, as the window shows them ----------------------------------------------

func _mission() -> Array:
	var talk := []
	for i in TEXTS.size():
		talk.append({"who": "hale" if i % 2 == 0 else "orlov", "say": TEXTS[i]})
	return made().lines({"talks": {"road": {"lines": talk}}, "briefing": [{"who": "hale", "say": "Good morning. The bridge has to be ours by nine."}]})


func _clips(names: Dictionary = {}, some := _mission()) -> RefCounted:
	var out: RefCounted = clips_gd.new()
	out.setup(lines_gd, cut, some, {}, names)
	return out


func _clip(name: String, seconds: float) -> Dictionary:
	return {"name": name, "data": PackedByteArray([1]), "kind": "mp3", "seconds": seconds, "voice": lines_gd.from_name(name).voice, "loud": PackedFloat32Array()}


func _of(all: Array, who: String) -> Array:
	return all.filter(func(l: Dictionary) -> bool: return l.who == who)


func test_clips_of_two_voices_at_once() -> void:
	var c := _clips({"orlov": "George"})
	var some := []
	for who in [["hale", "Rachel"], ["orlov", "George"]]:
		var all := _of(_mission(), who[0])
		for i in all.size():
			some.append(_clip("ElevenLabs_2026-12-27T18_%02d_00_%s_pre_s50.mp3" % [i, who[1]], lines_gd.seconds_for(all[i].text, 13.0)))
	some.shuffle()
	c.take(some)
	check(not c.together, "one clip for each line")
	same(c.by_voice, {"Rachel": "hale", "George": "orlov"} if c.by_voice.keys()[0] == "Rachel" else {"George": "orlov", "Rachel": "hale"}, "who speaks with which voice")
	check(c.rows.size() == 9 and c.unused().is_empty(), "every clip has a line")
	check(c.rows.all(func(r: Dictionary) -> bool: return absf(c.seconds(r) - lines_gd.seconds_for(r.line.text, 13.0)) < 0.001 and not c.is_odd(r)), "and it is the right one")
	same(c.voices_heard(), {"hale": "Rachel", "orlov": "George"} if c.voices_heard().keys()[0] == "hale" else {"orlov": "George", "hale": "Rachel"}, "what is kept for the next time")
	# By hand.
	var was: Array = c.rows.map(func(r: Dictionary) -> int: return r.clip)
	c.give(0, was[3])
	check(c.rows[0].clip == was[3] and c.rows[3].clip == was[0], "two change places")
	c.give(0, was[0])
	same(c.rows.map(func(r: Dictionary) -> int: return r.clip), was, "and back")
	c.shift(2, 1)
	check(c.rows[2].clip == -1 and c.rows[3].clip == was[2] and c.unused() == [was[-1]], "all go one further")
	c.shift(2, -1)
	same(c.rows.slice(0, 8).map(func(r: Dictionary) -> int: return r.clip), was.slice(0, 8), "and back again")


func test_which_text_a_recording_holds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var words := "the men wait behind barn until night comes over river and nobody sees them go home with six trucks full of bread".split(" ")
	var line := func() -> String: return " ".join(range(rng.randi_range(1, 16)).map(func(_i: int) -> String: return words[rng.randi() % words.size()])) + "."
	var talks := {}
	for k in 50:
		talks["talk_%d" % k] = {"lines": range(8).map(func(i: int) -> Dictionary: return {"who": ["hale", "orlov", "hale", "vega", "hale", "orlov", "hale", "hale"][i], "say": line.call()})}
	var some: Array = made().lines({"talks": talks})
	var right := {"told": 0, "not told": 0}
	var longest := 0
	for turn in 16:
		var who: String = ["hale", "orlov", "vega", "hale"][turn % 4]
		var out: Array = lines_gd.for_program(_of(some, who), "tags" if turn % 3 else "breaks")
		var part: Dictionary = out[rng.randi() % out.size()]
		var names: Array = part.lines.map(func(l: Dictionary) -> String: return l.called)
		var sound := _spoken(part.lines.map(func(l: Dictionary) -> String: return l.text), rng, 1.0, rng.randf_range(12.0, 18.0))
		for told in right:
			var c := _clips({}, some)
			if told == "told":
				c.texts = out.map(func(t: Dictionary) -> Dictionary: return {"who": who, "lines": t.lines.map(func(l: Dictionary) -> String: return l.called)})
			var from := Time.get_ticks_msec()
			c.take([_clip("a.mp3", sound.loud.size() / 100.0).merged({"loud": sound.loud}, true)])
			longest = maxi(longest, Time.get_ticks_msec() - from)
			if c.rows.map(func(r: Dictionary) -> String: return r.line.called) == names and c.rows.all(func(r: Dictionary) -> bool: return r.clip == 0):
				right[told] += 1
			if told == "told" and out.size() > 1:
				c.choose("", "vega" if who != "vega" else "hale")
				c.choose("", who)
				same(c.rows.map(func(r: Dictionary) -> String: return r.line.called), names, "found again after somebody else was tried")
				c.take_all()
				same(c.rows.size(), _of(some, who).size(), "or all of theirs, if the maker says so")
	print("        of 16 texts from 400 lines found: %s, the longest in %d ms" % [right, longest])
	check(right.told == 16, "one of the texts that went out")
	check(right["not told"] >= 14, "or one that the editor no longer remembers")


func test_two_lines_in_one_file() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var some := _mission()
	var sound := _spoken([TEXTS[1], TEXTS[3]], rng)
	var c := _clips({}, some)
	c.texts = [{"who": "orlov", "lines": ["road_2", "road_4"]}]
	c.asked_for = "orlov"
	c.take([_clip("a.mp3", sound.loud.size() / 100.0).merged({"loud": sound.loud}, true)])
	check(c.together, "two short lines are still two")
	same(c.rows.filter(func(r: Dictionary) -> bool: return r.clip == 0).map(func(r: Dictionary) -> String: return r.line.called), ["road_2", "road_4"], "and both have their part")


func test_only_what_this_mission_says() -> void:
	var c := _clips()
	var said := {}
	for l in c.lines:
		said[l.called] = lines_gd.as_said(l.text)
	var elsewhere := {}
	for n in said:
		elsewhere[n] = "Something else."
	var who: String = c.lines[0].who
	c.went_out([{"who": who, "lines": said}, {"who": "somebody", "lines": elsewhere}])
	same(c.asked_for, who, "a text of another mission doesn't count, although its lines have the same names")
	same(c.texts.size(), 1, "it is left out")
	var changed := said.duplicate()
	changed[changed.keys()[0]] = "It said this before."
	c.went_out([{"who": who, "lines": changed}])
	check(c.texts.size() == 1 and not c.texts[0].lines.has(changed.keys()[0]), "a line changed since is taken out of the text, the others stay")
	c.went_out([])
	check(c.texts.is_empty() and c.asked_for == "", "and nothing went out")


func test_another_take() -> void:
	var l := {"called": "road_1", "text": "Down.", "voice": "media/x.qoa", "again": true}
	same(lines_gd.state(l, {}), "again", "a line can wait for another take")
	check(lines_gd.waits("again"), "and goes out with the text")
	same(lines_gd.state(l, {"media/x.qoa": "Up."}), "changed", "what changed says so first")
	same(lines_gd.state(l.merged({"voice": null}, true), {}), "missing", "without a clip there is nothing to keep")
	# Others wait, too, and one of them would fit better. The one that was copied last gets the clip.
	var some := _mission()
	var last: Dictionary = some[-1]
	var c := _clips({}, some)
	c.went_out([{"who": last.who, "lines": {last.called: lines_gd.as_said(last.text)}}])
	c.take([_clip("take.mp3", lines_gd.seconds_for(some[0].text))])
	same(c.rows.map(func(r: Dictionary) -> String: return r.line.called), [last.called], "one clip after one copied line goes there")
	c.take_all()
	check(c.rows.size() > 1, "or to another, if the maker says so")


func test_the_pause_was_read_aloud() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var words := "the men wait behind barn until night comes over river and nobody sees them go home, with six trucks full. Bread".split(" ")
	var cut_right := 0
	var all := 0
	var noticed := 0
	var wrongly := 0
	for turn in 60:
		var texts := range(rng.randi_range(5, 20)).map(func(_i: int) -> String: return " ".join(range(rng.randi_range(2, 16)).map(func(_k: int) -> String: return words[rng.randi() % words.size()])) + ".")
		var talks := {"road": {"lines": texts.map(func(t: String) -> Dictionary: return {"who": "hale", "say": t})}}
		var with_words := []
		for t in texts:
			with_words.append_array([t, "Long pause."])
		with_words.pop_back()
		var sound := _spoken(with_words, rng, 0.45)
		var c := _clips({}, made().lines({"talks": talks}))
		c.take([_clip("a.mp3", sound.loud.size() / 100.0).merged({"loud": sound.loud}, true)])
		noticed += int(c.read_aloud)
		if c.rows.size() < texts.size():
			c.take_all()
		for i in texts.size():
			all += 1
			var is_: Array = sound.truth[i * 2]
			cut_right += int(absf(c.rows[i].from - is_[0]) < 0.06 and absf(c.rows[i].to - is_[1]) < 0.06)
		sound = _spoken(texts, rng, 0.9)
		c = _clips({}, made().lines({"talks": talks}))
		c.take([_clip("a.mp3", sound.loud.size() / 100.0).merged({"loud": sound.loud}, true)])
		wrongly += int(c.read_aloud)
	print("        pauses read out loud: noticed in %d of 60, %d of %d lines right. Without them suspected in %d" % [noticed, cut_right, all, wrongly])
	check(noticed >= 54, "words for a pause that were spoken are noticed")
	same(wrongly, 0, "and never where there are none")


func test_long_ogg_is_named() -> void:
	var c := _clips()
	c.take([_clip("all.ogg", 60.0).merged({"kind": "ogg"}, true)])
	check(not c.together and c.cant_cut(), "a long recording that can't be cut is named")
	c = _clips()
	c.take([_clip("one.ogg", 2.0).merged({"kind": "ogg"}, true)])
	check(not c.cant_cut(), "a short one is fine")


func test_lines_that_fit_are_left_alone() -> void:
	var some := _mission()
	for i in 4:
		some[i].voice = "media/x%d.mp3" % i
	var c := _clips({}, some)
	c.take(range(some.size() - 4).map(func(i: int) -> Dictionary: return _clip("%d.mp3" % i, lines_gd.seconds_for(some[i + 4].text))))
	same(c.rows.map(func(r: Dictionary) -> String: return r.line.called), some.slice(4).map(func(l: Dictionary) -> String: return l.called), "only those without a clip")
	c.with_done = true
	c.settle()
	same(c.rows.size(), some.size(), "or all, if the maker wants it")
	c = _clips({}, [])
	c.take([_clip("a.mp3", 2.0)])
	check(c.rows.is_empty() and c.unused() == [0], "a mission without lines")


func test_long_recordings_are_cut() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var some := _mission()
	var texts := some.map(func(l: Dictionary) -> String: return l.text)
	var a := _spoken(texts.slice(0, 5), rng)
	var b := _spoken(texts.slice(5), rng)
	var c := _clips()
	c.take([_clip("2.mp3", b.loud.size() / 100.0).merged({"loud": b.loud}, true), _clip("1.mp3", a.loud.size() / 100.0).merged({"loud": a.loud}, true)])
	check(c.together, "it is seen that these hold many lines")
	same(c.rows.map(func(r: Dictionary) -> int: return r.clip), [0, 0, 0, 0, 0, 1, 1, 1, 1], "two recordings, one after the other")
	for i in 5:
		check(absf(c.rows[i].from - a.truth[i][0]) < 0.1 and absf(c.rows[i].to - a.truth[i][1]) < 0.1, "line %d is cut where it is" % (i + 1))
	var was: Array = c.rows.map(func(r: Dictionary) -> Array: return [r.from, r.to])
	check(c.move_edge(1, "from", -1), "a beginning goes back to the pause before")
	check(c.rows[1].from < was[1][0] and c.rows[0].to < was[0][1] and c.rows[0].to < c.rows[1].from, "and the line before ends earlier")
	check(c.move_edge(1, "from", 1), "and forward again")
	same([[c.rows[0].from, c.rows[0].to], [c.rows[1].from, c.rows[1].to]], was.slice(0, 2), "as it was")
	check(not c.move_edge(4, "to", 1) and not c.move_edge(0, "from", -1) or c.rows[0].from <= was[0][0], "never into another recording")
	c.left_out[some[2].called] = true
	c.settle()
	check(c.rows[2].clip == -1 and c.rows.size() == 9, "a line that isn't in it stays without")
	for i in 200:
		c.move_edge(rng.randi() % 9, ["from", "to"][rng.randi() % 2], [1, -1][rng.randi() % 2])
	var last := 0.0
	for r in c.rows:
		if r.clip >= 0:
			check(r.from >= last - 0.001 and r.to > r.from, "pieces never lie on each other")
			last = r.to
