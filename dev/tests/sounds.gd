extends SceneTree
# Tests of what format/media.gd does with .mp3 and .wav files. Ogg Vorbis is in story.gd. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/sounds.gd
# Any script error counts as a failure. low.mp3 in the folder beside this is low.ogg of the Test Range, saved by ffmpeg.

const HOME := "res://scenario_box/"

var media: GDScript
var bad := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)
	media = load(HOME + "format/media.gd")
	_mp3()
	_strange_mp3()
	_wav()
	_strange_wav()
	_others()
	_loudness()
	OS.remove_logger(catcher)
	# The engine itself complains about some of the damaged ones, which is fine. Our own scripts mustn't.
	_at_random()
	for text in catcher.errors.slice(0, 5):
		check(false, "script error: " + text)
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	if not good:
		bad += 1


func why(b: PackedByteArray) -> String:
	return media.why_no_sound(b)


## A silent piece of an .mp3 with 128 kbit a second: 417 bytes and 1,152 samples at 44,100 a second.
func piece(second := 0xfb, third := 0x90, fourth := 0xc0, size := 417) -> PackedByteArray:
	var b := PackedByteArray([0xff, second, third, fourth])
	b.resize(size)
	return b


func many(count: int, one := piece()) -> PackedByteArray:
	var b := PackedByteArray()
	for i in count: b.append_array(one)
	return b


## The piece in front that counts the others. `says`: how many it says there are.
func counted(says: int, count: int) -> PackedByteArray:
	var b := piece()
	var tag := "Info".to_ascii_buffer() + PackedByteArray([0, 0, 0, 15, says >> 24 & 255, says >> 16 & 255, says >> 8 & 255, says & 255])
	for i in tag.size(): b[21 + i] = tag[i]
	return b + many(count)


func title(size: int) -> PackedByteArray:
	var b := "ID3".to_ascii_buffer() + PackedByteArray([3, 0, 0, size >> 21 & 127, size >> 14 & 127, size >> 7 & 127, size & 127])
	b.resize(10 + size)
	for i in range(10, b.size(), 7): b[i] = 0xff
	return b


func _mp3() -> void:
	var b := FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.mp3")
	var as_ogg: AudioStream = media.sound_from(FileAccess.get_file_as_bytes("res://test_scenarios/test_range/media/low.ogg"))
	var x: Dictionary = media.look_through(b)
	check(x.why == "" and x.kind == "mp3" and absf(x.seconds - as_ogg.get_length()) < 0.05, "an ordinary .mp3: %.2f s, as .ogg %.2f" % [x.seconds, as_ogg.get_length()])
	var made: AudioStream = media.sound_from(b)
	check(made is AudioStreamMP3 and absf(made.get_length() - x.seconds) < 0.001, "and the engine finds the same length")
	check(b.slice(0, 3).get_string_from_ascii() == "ID3" and x.data[0] == 0xff and not x.data.hex_encode().contains("Somebody".to_ascii_buffer().hex_encode()), "without the maker's name")
	check(media.look_through(x.data).data == x.data, "a cleaned one stays as it is")
	check(why(many(40)) == "" and absf(media.look_through(many(40)).seconds - 40 * 1152 / 44100.0) < 0.001, "one without a count is counted")
	var pictured := title(600000) + many(20) + "TAG".to_ascii_buffer() + many(1, piece()).slice(0, 125)
	check(media.look_through(pictured).data == many(20), "a large picture in front and a title behind are left out")
	check(media.look_through(many(9) + title(300) + many(9)).data == many(18), "and one in the middle")


func _strange_mp3() -> void:
	for says in [0, 1, 39, 0x7fffffff, 0xffffffff]:
		var x: Dictionary = media.look_through(counted(says, 40))
		var made: AudioStream = media.sound_from(counted(says, 40))
		check(x.why == "" and absf(x.seconds - 40 * 1152 / 44100.0) < 0.001 and absf(made.get_length() - x.seconds) < 0.001, "one that says it has %d pieces has 40" % says)
	check(why(many(20) + many(20, piece(0xfb, 0x94, 0xc0, 384))).contains("different sample rates"), "two rates in one file")
	check(why(many(20) + many(20, piece(0xfb, 0x90, 0x00))).contains("one and two channels"), "one channel, then two")
	check(media.look_through(many(20) + piece().slice(0, 100)).data == many(20), "a last piece that was cut off goes")
	var holes := many(5)
	for i in 5: holes += "rubbish".to_ascii_buffer() + many(5)
	check(media.look_through(holes).data == many(30), "a little rubbish in between, too")
	var rubbish := PackedByteArray(); rubbish.resize(3000000); rubbish.fill(0xff)
	var before := Time.get_ticks_msec()
	check(why(many(20) + rubbish + many(20)).contains("damaged") and Time.get_ticks_msec() - before < 200, "much of it is refused, and quickly")
	check(why(title(5000)).contains("damaged") and why("ID3".to_ascii_buffer() + PackedByteArray([3, 0, 0, 127, 127, 127, 127, 0, 0])) != "", "a title without a sound")
	check(why(many(3)) != "", "far too short")
	check(why(many(40, piece(0xfb, 0x00))) != "", "pieces that don't say how long they are")


func tone(rate := 44100, seconds := 1.0, both := false) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(int(rate * seconds) * (4 if both else 2))
	for i in b.size() / 2: b.encode_s16(i * 2, int(16000 * sin(i * 0.05)))
	return b


func _wav() -> void:
	var plain: PackedByteArray = media.wav_file(tone(), 44100, 1)
	var x: Dictionary = media.look_through(plain)
	check(x.why == "" and x.kind == "wav" and x.data == plain and x.seconds == 1.0, "a plain .wav stays as it is")
	var made: AudioStreamWAV = media.sound_from(plain)
	check(made != null and made.data == tone() and made.mix_rate == 44100 and not made.stereo, "and is played with the same samples")
	var more := plain.slice(0, 12) + "LIST".to_ascii_buffer() + PackedByteArray([5, 0, 0, 0, 1, 2, 3, 4, 5, 0]) + plain.slice(12) + "id3 ".to_ascii_buffer() + PackedByteArray([4, 0, 0, 0, 1, 2, 3, 4])
	check(media.look_through(more).data == plain, "what else is in the file is left out")
	for x_ in [[8, false], [24, false], [32, false], [32, true], [64, true]]:
		var some := PackedByteArray(); some.resize(4410 * 2 * x_[0] / 8)
		if x_[1] and x_[0] == 32:
			for i in some.size() / 4: some.encode_float(i * 4, 0.5)
		made = media.sound_from(media.wav_file(some, 44100, 2, x_[0], x_[1]))
		check(made != null and made.stereo and absf(made.get_length() - 0.1) < 0.001, "%d bits%s" % [x_[0], " with a point" if x_[1] else ""])
		if x_[1] and x_[0] == 32:
			check(made.data.decode_s16(400) == 16384, "turned into the right samples")
	var open_end := plain.duplicate()
	open_end.encode_u32(40, 0xffffffff)
	open_end.encode_u32(4, 0xffffffff)
	check(media.look_through(open_end).data == plain, "one whose length was never written down goes on to its end")
	var cut := plain.slice(0, 5001)
	check(media.look_through(cut).samples.size() == 4956, "one that was cut off ends there, after a whole sample")


func _strange_wav() -> void:
	var plain: PackedByteArray = media.wav_file(tone(), 44100, 1)
	for x in [[20, 0x11, "packed"], [20, 6, "packed"], [22, 6, "6 channels"], [22, 0, "0 channels"], [34, 12, "packed"], [34, 0, "packed"], [24, 100, "samples a second"], [24, 65535, ""], [16, 60000, "damaged"], [40, 0, "no sound"], [12, 0, "damaged"]]:
		var b := plain.duplicate()
		b.encode_u16(x[0], x[1])
		if x[0] == 40: b.encode_u16(42, 0)
		check(why(b) == "" if x[2] == "" else why(b).contains(x[2]), "%d at %d: %s" % [x[1], x[0], why(b)])
	# The engine's own reader asks for as much memory as this says a title has.
	var huge := plain.slice(0, 36) + "LIST".to_ascii_buffer() + PackedByteArray([255, 255, 255, 127]) + "INFOINAM".to_ascii_buffer() + PackedByteArray([255, 255, 255, 127]) + plain.slice(36)
	check(why(huge).contains("damaged"), "a title of 2 GB in a file of 88 KB")
	var tiny := plain.slice(0, 12)
	for i in 200000: tiny.append_array(PackedByteArray([1, 1, 1, 1, 0, 0, 0, 0]))
	var before := Time.get_ticks_msec()
	check(why(tiny).contains("damaged") and Time.get_ticks_msec() - before < 100, "200,000 empty parts are refused quickly")


func _others() -> void:
	for x in [["fLaC", "FLAC"], ["FORM", "AIFF"], ["\u0001\u0001\u0001\u0001ftypM4A ", "M4A"], ["Hello, this is a text.", "isn't a sound"], ["", "isn't a sound"]]:
		var b: PackedByteArray = x[0].to_ascii_buffer()
		if b.size() > 0 and b.size() < 20: b.resize(300)
		check(why(b).contains(x[1]), "%s: %s" % [x[1], why(b)])
	check(media.why_no_sound(many(40), "wav").contains("its name ends in .wav") and media.why_no_sound(many(40), "mp3") == "", "the name has to say what is in it")


func _loudness() -> void:
	var quiet := PackedByteArray(); quiet.resize(44100)
	var stream: AudioStream = media.sound_from(media.wav_file(quiet + tone() + quiet, 44100, 1))
	var all: PackedFloat32Array = media.loudness_over_time(stream, 0.05)
	check(all.size() == 40, "two seconds in steps of 0.05: %d" % all.size())
	check(all[5] == -80.0 and all[35] == -80.0 and absf(all[20] + 9.2) < 0.5, "silence, a tone, silence: %s %s %s" % [all[5], all[20], all[35]])
	check(media.loudness_over_time(null).is_empty(), "nothing has none")


## Whatever is wrong in a file: no script error, no crash, and the length is what our own code says.
func _at_random() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 27
	var good := [FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.mp3"), counted(40, 40), media.wav_file(tone(44100, 0.3), 44100, 1), media.wav_file(tone(44100, 0.3), 44100, 2, 24)]
	var through := 0
	var wrong := 0
	for i in 1200:
		var b: PackedByteArray = good[i % 4].duplicate()
		for k in dice.randi_range(1, 12):
			var where := dice.randi() % (b.size() if i % 3 == 0 else 60 if i % 4 > 1 else 700)
			b[where] = dice.randi() % 256 if k % 2 else 0xff
		if i % 5 == 0:
			b = b.slice(0, dice.randi() % b.size())
		var x: Dictionary = media.look_through(b)
		var made: AudioStream = media.sound_from(b)
		if made != null:
			through += 1
			made.instantiate_playback().start(0.0)
			var player := made.instantiate_playback()
			player.start(0.0)
			player.mix_audio(1.0, 30000)
			if absf(made.get_length() - x.seconds) > 0.03:
				wrong += 1
	check(through > 300 and through < 1200, "of 1,200 damaged files some get through, some don't: %d" % through)
	check(wrong < 12, "their length is known beforehand: %d are off" % wrong)
