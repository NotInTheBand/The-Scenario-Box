extends SceneTree
# Tests of talking without words, screens/noises.gd, and of who talks that way. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/noises.gd
#   ... -- hear <folder>      writes a .wav of every noise, to listen to
# Any script error counts as a failure.

const HOME := "res://scenario_box/"
const SAYS := "Hold your fire. They haven't seen us yet, so keep low and wait for my word! Is that a truck?"

var bad := 0
var noises: RefCounted
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)                 # a part that can't be loaded stops this function, and then this counts
	noises = load(HOME + "screens/noises.gd").new()
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "hear":
		_hear(args[1])
		return
	_words()
	_when_letters_come()
	_every_noise()
	_any_text()
	_people()
	_who_talks_how()
	_in_time()
	for e in catcher.errors:
		check(false, e)
	print("%d failed" % bad)
	quit(mini(bad, 1))


func check(good: bool, what: String) -> void:
	if not good:
		bad += 1
		print("WRONG: ", what)


func _hear(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	for kind in noises.KINDS:
		noises.line(SAYS, {"kind": kind, "pitch": 100}, INF).save_to_wav(folder.path_join(kind + ".wav"))
	quit(0)


func _words() -> void:
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json"))
	check(words.noises.keys().all(func(n): return noises.KINDS.has(n)) and words.noises.size() == noises.KINDS.size(), "the list of words has every noise, and no other")
	var pitch: Dictionary = words.parts.people.fields.noise_pitch
	check(noises.voice_of({"noise_pitch": 1000.0}, "a").pitch == pitch.most and noises.voice_of({"noise_pitch": 1.0}, "a").pitch == pitch.least, "a pitch stays within what the list of words says")


func _when_letters_come() -> void:
	for seconds in [0.5, 2.0, 7.0, INF]:
		var at: PackedFloat32Array = noises.times(SAYS, seconds)
		check(at.size() == SAYS.length() and at[0] == 0.0, "each letter has its time")
		check(range(1, at.size()).all(func(i): return at[i] >= at[i - 1]), "and none comes before the one in front of it")
		check(at[-1] < seconds, "all of it is there before the line goes, in %s s" % seconds)
	var reader: GDScript = load(HOME + "format/reader.gd")
	var at: PackedFloat32Array = noises.times(SAYS, reader.seconds_for(SAYS.length()))
	check(is_equal_approx(at[-1], noises.times(SAYS, INF)[-1]), "a usual line has time enough for its pauses")
	check(noises.times("", 3.0).is_empty(), "nothing to say")
	check(noises.times("Wait...", INF)[-1] < 0.3, "three dots are one pause")
	check(noises.times("3.5 km", INF)[2] < 0.2, "a dot inside a number is none")


func _every_noise() -> void:
	for kind in noises.KINDS:
		for pitch in [50, 100, 200]:
			for by in ["near", "radio"]:
				var made: AudioStreamWAV = noises.line(SAYS, {"kind": kind, "pitch": pitch}, 7.0, by)
				var what := "%s at %d, %s" % [kind, pitch, by]
				check(made.get_length() > 2.0 and made.get_length() < 7.0, what + " is as long as the text needs")
				var most := 0
				var loud := 0.0
				var first := int(noises.KINDS[kind].long * noises.RATE)
				for i in first:
					var x: int = made.data.decode_s16(i * 2)
					most = maxi(most, absi(x))
					loud += x * x
				loud = sqrt(loud / first) / 32767.0
				check(most <= noises.LOUDEST * 32767.0 + 1.0, what + " is never too loud: %d" % most)
				check(loud > 0.05, what + " can be heard: %.3f" % loud)
				check(absi(made.data.decode_s16(0)) < 3000 and absi(made.data.decode_s16(first * 2 - 2)) < 700, what + " begins and ends without a crack")
	var a: PackedByteArray = noises.line(SAYS, {"kind": "gruff", "pitch": 90}, 7.0).data
	check(a == load(HOME + "screens/noises.gd").new().line(SAYS, {"kind": "gruff", "pitch": 90}, 7.0).data, "everybody hears the same")
	check(a != noises.line(SAYS, {"kind": "gruff", "pitch": 91}, 7.0).data, "another pitch sounds different")
	check(a != noises.line(SAYS, {"kind": "gruff", "pitch": 90}, 7.0, "shout").data, "a shout, too")


# Other writings, and what isn't one.
func _any_text() -> void:
	var voice := {"kind": "mumble", "pitch": 100}
	for text in ["Стой! Кто идёт?", "Σταμάτα εκεί", "止まれ！誰だ？", "멈춰! 누구냐?", "توقف! من هناك؟", "עצור! מי שם?", "STRAẞE İSTANBUL", "42", "Nnngh", "क्या हुआ?"]:
		check(noises.line(text, voice, 3.0) != null, "\"%s\" is heard" % text)
	for text in ["", "...", "?!", "   ", "\n", "—"]:
		check(noises.line(text, voice, 3.0) == null, "%s has no noise" % JSON.stringify(text))
	var long: AudioStreamWAV = noises.line("word ".repeat(120), voice, 0.1)
	check(long != null and long.get_length() < 2.0, "a long text in no time doesn't go on after it")
	var up: Array = noises._noises("Is that a truck?", noises.times("Is that a truck?", INF), 0.1, false)
	var down: Array = noises._noises("It was a truck.", noises.times("It was a truck.", INF), 0.1, false)
	check(up[-1].note > up[-2].note and down[-1].note < down[-2].note, "a question goes up at its end, a statement down")


func _people() -> void:
	var heard := {}
	for who in ["hale", "orlov", "riker", "voss", "medic", "narrator", "base", "driver"]:
		var voice: Dictionary = noises.voice_of({}, who)
		check(voice == noises.voice_of({}, who) and voice.kind in noises.USUAL, who + " always sounds the same")
		heard[voice] = true
	check(heard.size() >= 6, "eight people have at least six voices: %d" % heard.size())
	_languages()
	_all_apart()
	check(noises.voice_of({"noise": "robot"}, "hale").kind == "robot", "the maker's choice goes first")
	for strange in [{"noise": 7}, {"noise": "none"}, {"noise": null, "noise_pitch": "high"}, {"noise_pitch": []}]:
		check(noises.voice_of(strange, "hale") == noises.voice_of({}, "hale"), "%s counts for nothing" % strange)


# From every language about as many noises as somebody speaks syllables, whatever its letters are.
func _languages() -> void:
	var reader: GDScript = load(HOME + "format/reader.gd")
	for x in [["Two on the bridge, one asleep by the truck.", 11], ["Dwóch na moście, jeden śpi przy ciężarówce.", 12], ["Двое на мосту, один спит у грузовика.", 13],
			["桥上有两个人，一个在卡车旁边睡着了。", 16], ["橋の上に二人、一人はトラックのそばで寝ている。", 22], ["다리 위에 두 명, 한 명은 트럭 옆에서 자고 있다.", 18],
			["اثنان على الجسر وواحد نائم بجانب الشاحنة.", 16], ["सड़क पर दो लोग सो रहे हैं।", 11], ["สองคนบนสะพาน คนหนึ่งหลับอยู่ข้างรถบรรทุก", 14], ["Grid 1240.", 5], ["Krk, vlk. Hmm!", 3]]:
		var text: String = x[0]
		var many: int = noises._noises(text, noises.times(text, reader.seconds_for(reader.letters_of(text))), 0.108, false).size()
		check(many >= x[1] * 0.45 and many <= x[1] * 1.3, "%s: %d noises for %d syllables" % [text, many, x[1]])


func _alike(all: Dictionary) -> int:
	var many := 0
	for a in all:
		for b in all:
			many += int(a < b and all[a].kind == all[b].kind and absi(all[a].pitch - all[b].pitch) < noises.ALIKE)
	return many


func _all_apart() -> void:
	var names := ["hale", "orlov", "riker", "voss", "medic", "narrator", "base", "driver", "ann", "ben", "cole", "dora", "eli", "fay", "gus", "ida"]
	var chance := RandomNumberGenerator.new()
	chance.seed = 4
	var wrong := []
	for i in 200:
		var some := {}
		for k in names.size():
			some["%s_%d" % [names[k], chance.randi() % 100]] = {}
		if _alike(noises.voices_of(some, [], {})) > 0:
			wrong.append(some.keys())
		var four := some.keys().slice(0, 4)
		var kinds := {}
		var all: Dictionary = noises.voices_of(some, [], {"t": {"lines": four.map(func(who: String) -> Dictionary: return {"who": who})}})
		for who in four:
			kinds[all[who].kind] = true
		if kinds.size() < 4:
			wrong.append(four)
	check(wrong.is_empty(), "sixteen people never sound alike, and the four who talk have four kinds of noises: %s" % [wrong.slice(0, 2)])
	var mission := {"voss": {}, "hale": {}, "ann": {"noise": "robot"}, "ben": {"noise": "robot"}, "cole": {"noise": "blip", "noise_pitch": 100}}
	var pack := {"riker": {}, "base": {}}
	var here: Dictionary = noises.voices_of(pack.merged(mission), ["riker", "base"], {})
	check(here.ann.kind == "robot" and here.ben.kind == "robot" and _alike(here) == 0, "two with the same kind differ in pitch: %s" % here)
	check(here.cole == {"kind": "blip", "pitch": 100}, "the maker's choice stays")
	var there: Dictionary = noises.voices_of(pack.merged({"zoe": {}, "aaron": {}}), ["riker", "base"], {})
	check(there.riker == here.riker and there.base == here.base, "whom the pack shares sounds the same in each mission")
	var turned := {}
	for who in ["cole", "ben", "ann", "hale", "voss", "base", "riker"]:
		turned[who] = mission.get(who, {})
	check(noises.voices_of(turned, ["base", "riker"], {}) == here, "the order in the file doesn't count")
	check(noises.voices_of({"a": 7, 3: {}, "b": {"noise": 5}}, [], {"t": 4, "u": {"lines": [1, {"who": 2}]}}).keys() == ["b"], "damaged entries do no harm")


func _who_talks_how() -> void:
	var reader: GDScript = load(HOME + "format/reader.gd")
	var n := {"talking": "noises"}
	check(reader.talking_of({}, {}, {}) == "voices" and reader.talking_of(null, 3, []) == "voices", "as always, if nobody says anything")
	check(reader.talking_of({}, {}, n) == "noises" and reader.talking_of({}, {"talking": "text"}, n) == "text" and reader.talking_of({"talking": "mixed"}, {"talking": "text"}, n) == "mixed", "the line goes first, then the person, then the scenario")
	check(reader.talking_of({"talking": "loud"}, {}, n) == "noises", "a word that isn't one counts for nothing")
	check(reader.wants_recording({}, {}, {}) and not reader.wants_recording({}, {}, n), "who needs a recording")


# What has to be made in a single frame may not stop it. A frame goes on until its time is up, so it takes that long and at
# most one noise more. A busy computer now and then stops somebody for a while, and with dozens of frames one of them was
# hit in each of three rounds (GitHub's Windows, December 2026). So each noise counts with the best of its three times, and
# of the frames the middle one. As fast as this computer is (pace.gd).
func _in_time() -> void:
	var voice := {"kind": "gruff", "pitch": 88}
	var slowness: float = maxf(1.0, load("res://dev/tests/pace.gd").slowness())
	var best := {}                    # noise: its best time
	var middle := INF
	var took := INF
	for i in 3:
		var fresh: RefCounted = load(HOME + "screens/noises.gd").new()
		fresh.prepare(voice, "radio")
		var alone: RefCounted = load(HOME + "screens/noises.gd").new()
		for key: Array in fresh._to_make:
			var start := Time.get_ticks_usec()
			alone._noise.callv(key)
			best[key] = minf(best.get(key, INF), (Time.get_ticks_usec() - start) / 1000.0)
		var frames := []
		while true:
			var from := Time.get_ticks_usec()
			var more: bool = fresh.make_some()
			frames.append((Time.get_ticks_usec() - from) / 1000.0)
			if not more:
				break
		frames.sort()
		middle = minf(middle, frames[frames.size() / 2])
		var many: int = fresh._made.size()
		var before := Time.get_ticks_usec()
		fresh.line(SAYS.repeat(6), voice, 40.0, "radio")
		took = minf(took, (Time.get_ticks_usec() - before) / 1000.0)
		check(fresh._made.size() == many, "nothing is missing when the line comes")
	var worst: float = noises.AT_ONCE / 1000.0 + best.values().max()
	print("a frame of preparing %.1f ms, at worst %.1f ms, the longest line %.1f ms, on a computer %.1f times as slow as usual" % [middle, worst, took, slowness])
	check(took < 8.0 * slowness and middle < 8.0 * slowness and worst < 8.0 * slowness, "that is quick enough")
