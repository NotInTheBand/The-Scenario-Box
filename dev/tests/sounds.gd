extends SceneTree
# Tests of what format/media.gd does with .mp3 and .wav files (Ogg Vorbis is in story.gd), of edit/take_in.gd, which turns other
# kinds into a .wav, and of edit/clips.gd, which evens recordings out. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/sounds.gd
# Any script error counts as a failure. The sounds in the folder beside this are low.ogg of the Test Range, saved by ffmpeg.

const HOME := "res://scenario_box/"

var media: GDScript
var bad := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _tracks_alike() -> void:
	var clips: GDScript = load("res://scenario_box/edit/clips.gd")
	var one := func(level: float, peak: float) -> Dictionary:
		var levels := PackedFloat32Array()
		levels.resize(200)
		levels.fill(level)
		return {"levels": levels, "peak": peak}
	check(clips.alike([one.call(-10.0, -2.0), one.call(-20.0, -8.0)]) == [-5.0, 5.0], "they meet in the middle")
	check(clips.alike([one.call(-10.0, -2.0), one.call(-20.0, -3.0)]) == [-8.0, 2.0], "but none so loud that it crackles")
	check(clips.alike([one.call(-15.0, -3.0), one.call(-15.4, -3.0), one.call(-80.0, -80.0)]) == [0.0, 0.0, 0.0], "small differences and silence stay")
	check(clips.alike([]) == [], "none at all")
	check(clips.alike([one.call(-14.0, -2.0), one.call(-16.0, -3.0), one.call(-45.0, -1.0)]) == [-17.0, -15.0, 0.0], "one very soft track with a loud moment doesn't take the others down with it")
	for x in [[-20.0, -5.0, ""], [-34.0, -14.0, ""], [-38.0, -20.0, "far"], [-34.0, -2.0, "click"], [-90.0, -90.0, ""]]:
		check(clips.stays_soft(one.call(x[0], x[1]).levels, x[1]) == x[2], "a voice of %d dB with %d at its loudest: \"%s\"" % x)


func _initialize() -> void:
	await process_frame      # so that players of sounds have a tree to be in
	OS.add_logger(catcher)
	quit(2)
	media = load(HOME + "format/media.gd")
	_mp3()
	_strange_mp3()
	_wav()
	_strange_wav()
	_others()
	_tables()
	_channels()
	_loudness()
	_taken_in()
	_packed_small()
	_evened()
	_clips_of_a_pack()
	_in_a_zip()
	_tracks_alike()
	OS.remove_logger(catcher)
	# The engine itself complains about some of the damaged ones, which is fine. Our own scripts mustn't.
	_at_random()
	_taken_at_random()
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


## What stands at the head of an .ogg, with one table: how it is packed, as the Vorbis description lays it out.
func head(least: int, step: int, curve := 1) -> PackedByteArray:
	var bits := []
	for x in [[1, 8], [0, 48], [0, 8], [0x564342, 24], [1, 16], [1, 24], [0, 2], [0, 5], [1, 4], [least, 32], [step, 32], [3, 4], [0, 1], [0, 4], [0, 6], [0, 16], [0, 6], [curve, 16], [0, 5], [0, 2], [8, 4], [0, 40]]:
		for i in x[1]:
			bits.append(x[0] >> i & 1)
	var b := PackedByteArray()
	b.resize(ceili(bits.size() / 8.0))
	for i in bits.size():
		b[i >> 3] |= bits[i] << (i & 7)
	return b


func _tables() -> void:
	var one := 788 << 21 | 1
	check(why(FileAccess.get_file_as_bytes("res://test_scenarios/test_range/media/calm.ogg")) == "", "an ordinary .ogg is played")
	check(media._table_value(788 << 21 | 5) == 5.0 and media._table_value(1 << 31 | 787 << 21 | 5) == 2.5, "numbers in tables are read as they are meant")
	check(media._tables_are_usual(head(one, one)), "an ordinary table")
	check(not media._tables_are_usual(head(one, 820 << 21 | 1)) and not media._tables_are_usual(head(1 << 31 | 1023 << 21 | 1, one)), "one with numbers that no program writes")
	check(not media._tables_are_usual(head(one, one, 0)), "a kind of curve that nobody uses any more")


func _channels() -> void:
	var sound: Node = load(HOME + "screens/sound.gd").new()
	root.add_child(sound)
	sound._make_channels()
	for what in sound.CHANNELS:
		var name_: String = sound.CHANNELS[what]
		var i := AudioServer.get_bus_index(name_)
		if what in sound.MADE_HERE:
			check(i > 0 and AudioServer.get_bus_effect_count(i) == 0, "%s changes nothing about our own sounds" % name_)
			continue
		var last := AudioServer.get_bus_effect_count(i) - 1
		check(i > 0 and last >= 0 and AudioServer.get_bus_effect(i, last) is AudioEffectHardLimiter, "%s ends with a limiter" % name_)
	sound.free()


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
	var good := [FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.mp3"), counted(40, 40), media.wav_file(tone(44100, 0.3), 44100, 1), media.wav_file(tone(44100, 0.3), 44100, 2, 24), media.qoa_from(media.wav_file(tone(44100, 0.3), 44100, 1))]
	var through := 0
	var wrong := 0
	for i in 1500:
		var b: PackedByteArray = good[i % 5].duplicate()
		for k in dice.randi_range(1, 12):
			var where := dice.randi() % (b.size() if i % 3 == 0 else 60 if i % 5 > 1 else 700)
			b[where] = dice.randi() % 256 if k % 2 else 0xff
		if i % 7 == 0:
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
	check(through > 300 and through < 1500, "of 1,500 damaged files some get through, some don't: %d" % through)
	check(wrong < 12, "their length is known beforehand: %d are off" % wrong)


func _in_a_zip() -> void:
	var takes: GDScript = load(HOME + "edit/take_in.gd")
	var unzip: GDScript = load(HOME + "share/unzip.gd")
	var taker = takes.new()
	taker.media = media
	taker.clips = load(HOME + "edit/clips.gd")
	taker.unzip = unzip
	var a: PackedByteArray = media.wav_file(tone(44100, 0.5), 44100, 1)
	var to := "user://clips.zip"
	var write := func(all: Dictionary) -> void:
		var packer := ZIPPacker.new()
		packer.open(to)
		for n in all:
			packer.start_file(n)
			packer.write_file(all[n])
			packer.close_file()
		packer.close()
	write.call({"b/clip_10.wav": a, "b/clip_2.wav": a, "__MACOSX/b/._clip_2.wav": a, "read me.txt": a})
	var some: Array = takes.in_zip(to, unzip, 10)
	check(some == [to + "/b/clip_2.wav", to + "/b/clip_10.wav"], "the sounds in a .zip, in their order: %s" % [some])
	check(takes.in_zip(to, unzip, 1).size() == 1, "never more than asked for")
	var x: Dictionary = taker.from_file(some[0])
	check(x.why == "" and x.kind == "qoa" and x.path.get_file() == "clip_2.wav", "one comes out like a file: %s" % x.why)
	check(taker.bytes_of(some[0], a.size() - 1).why == "media.too_large" and taker.bytes_of(to + "/no.wav", 9999).why == "media.unreadable", "too large, or not there")
	check(taker.from_file(to).why == "media.zip", "one with nothing in it says so")
	write.call({"pack.json": a, "media/a.wav": a})
	check(takes.in_zip(to, unzip, 10).is_empty(), "a whole scenario isn't a bundle of clips")
	var b := FileAccess.get_file_as_bytes(to)
	FileAccess.open(to, FileAccess.WRITE).store_buffer(b.slice(0, b.size() / 2))
	check(takes.in_zip(to, unzip, 10).is_empty() and taker.bytes_of(to + "/media/a.wav", 999999).why == "media.unreadable", "half a .zip does no harm")
	DirAccess.remove_absolute(to)


var m4a: GDScript = load(HOME + "edit/m4a.gd")
var m4a_tables: GDScript = load(HOME + "edit/m4a_tables.gd")


func take(b: PackedByteArray) -> Dictionary:
	var made = load(HOME + "edit/take_in.gd").new()
	made.media = media
	made.m4a = m4a
	made.m4a_tables = m4a_tables
	return made.take(b)


## An AIFF around these samples, which have their high byte first.
func aiff(samples: PackedByteArray, bits := 16) -> PackedByteArray:
	var frames := samples.size() * 8 / bits
	return "FORM".to_ascii_buffer() + PackedByteArray([0, 0, 0, 0]) + "AIFFCOMM".to_ascii_buffer() + PackedByteArray([0, 0, 0, 18, 0, 1, frames >> 24 & 255, frames >> 16 & 255, frames >> 8 & 255, frames & 255, 0, bits, 0x40, 0x0e, 0xac, 0x44, 0, 0, 0, 0, 0, 0]) \
		+ "SSND".to_ascii_buffer() + PackedByteArray([0, 0, samples.size() + 8 >> 8, samples.size() + 8 & 255, 0, 0, 0, 0, 0, 0, 0, 0]) + samples


func _taken_in() -> void:
	var plain: PackedByteArray = media.wav_file(tone(44100, 0.3), 44100, 1)
	check(take(plain).data == plain and take(plain).from == "", "a plain .wav is taken as it is")
	var twice := PackedByteArray()
	for i in range(0, 200, 2): twice.append_array(tone(44100, 0.3).slice(i, i + 2) + tone(44100, 0.3).slice(i, i + 2))
	check(take(media.wav_file(twice + twice + twice + twice + twice, 44100, 2)).data.slice(44, 244) == tone(44100, 0.3).slice(0, 200), "the same on both ears becomes one channel")
	var both := tone(44100, 0.3, true)
	check(media.look_through(take(media.wav_file(both, 44100, 2)).data).channels == 2, "two different ones stay two")
	for side in 2:
		var lonely := PackedByteArray()
		lonely.resize(44100 * 4)
		for i in 44100:
			lonely.encode_s16(i * 4 + side * 2, int(9000 * sin(i * 0.05)))
			lonely.encode_s16(i * 4 + 2 - side * 2, i % 41 - 20)
		var heard: Dictionary = media.look_through(take(media.wav_file(lonely, 44100, 2)).data)
		check(heard.channels == 1 and range(0, 44100, 97).all(func(i: int) -> bool: return heard.samples.decode_s16(i * 2) == int(9000 * sin(i * 0.05))), "a microphone on one side only is heard on both, %d" % side)
	var x: Dictionary = media.look_through(take(media.wav_file(tone(96000, 0.3), 96000, 1)).data)
	check(x.rate == 48000 and absf(x.seconds - 0.3) < 0.001, "more samples than anybody hears become 48,000")
	var wide := PackedByteArray(); wide.resize(4410); wide.fill(192)
	x = media.look_through(take(media.wav_file(wide, 44100, 1, 8)).data)
	check(x.bits == 16 and x.samples.decode_s16(100) == 16384, "8 bits become 16")
	var turned := tone(44100, 0.3)
	turned.bswap16()
	x = take(aiff(turned))
	check(x.why == "" and x.from == "AIFF" and x.data == plain, "AIFF becomes the same .wav: %s" % x.why)
	x = take(FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.flac"))
	var all: Dictionary = media.look_through(x.data)
	check(x.why == "" and x.from == "FLAC" and x.kind == "wav" and absf(all.seconds - 0.5) < 0.001, "FLAC becomes a .wav: %s" % x.why)
	# FLAC brings a sum over all its samples along, so the outcome can be compared with what went in.
	var flac := FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.flac")
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(all.samples)
	check(h.finish() == flac.slice(26, 42), "with exactly its samples")
	var long := flac.duplicate()
	long[22] = 255
	check(take(long).why.contains("too long"), "one that says it is endless is refused at once")
	_unpacked_m4a()
	var law := PackedByteArray(); law.resize(4410); law.fill(0xd5)
	for form in [6, 7]:
		x = media.look_through(take(media.wav_file(law, 44100, 1, 8)).data)
		var b: PackedByteArray = media.wav_file(law, 44100, 1, 8)
		b.encode_u16(20, form)
		x = take(b)
		check(x.why == "" and media.look_through(x.data).samples.decode_s16(0) == {6: 8, 7: 716}[form], "a telephone's .wav, %d" % form)
	var mp3 := FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.mp3")
	check(take(mp3).kind == "mp3" and take(mp3).data == media.look_through(mp3).data, "an .mp3 stays one")
	check(take("Hello, this is a text.".to_ascii_buffer()).why != "" and take(PackedByteArray()).why != "", "anything else is refused")


# What was packed in two.m4a: silence, a tone that begins and ends at once, another one that fades. Left and right differ.
func _two(i: int, right: bool) -> float:
	var t := i / 24000.0
	if t > 0.2 and t < 0.45:
		return 0.5 * sin(TAU * (700 if right else 300) * t)
	return 0.3 * sin(TAU * 900 * t) * exp(-(t - 0.5) * 12) if t >= 0.5 else 0.0


func _unpacked_m4a() -> void:
	var b := FileAccess.get_file_as_bytes("res://dev/tests/sounds/two.m4a")
	var x := take(b)
	var all: Dictionary = media.look_through(x.data)
	check(x.why == "" and x.from == "AAC" and x.kind == "wav" and all.rate == 24000 and all.channels == 2, "what a phone records becomes a .wav: %s" % x.why)
	check(all.samples.size() == 18000 * 4, "without what the packing put around it: %d" % (all.samples.size() / 4))
	var wrong := 0.0
	var whole := 0.0
	for i in all.samples.size() / 4:
		for c in 2:
			var meant := _two(i, c == 1)
			wrong += pow(all.samples.decode_s16(i * 4 + c * 2) / 32768.0 - meant, 2)
			whole += meant * meant
	check(wrong < whole * 0.003, "and it sounds like what went in: %.5f of it is wrong" % (wrong / whole))
	var other := b.duplicate()
	var at := b.hex_encode().find("6d703461", b.hex_encode().find("73747364")) / 2     # "mp4a" after "stsd"
	for i in 4: other[at + i] = "alac".unicode_at(i)
	check(take(other).why.contains("can't be read"), "one that is packed in another way says so: %s" % take(other).why)
	check(take(b.slice(0, b.size() / 2)).why != "", "half a file is refused")
	var lossless := take(FileAccess.get_file_as_bytes("res://dev/tests/sounds/lossless.m4a"))
	check(lossless.why == "" and lossless.data == take(FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.flac")).data, "what an iPhone saves as Lossless comes out as it went in: %s" % lossless.why)


func _packed_small() -> void:
	for both in [false, true]:
		var samples := tone(44100, 0.7, both)
		var wav: PackedByteArray = media.wav_file(samples, 44100, 2 if both else 1)
		var b: PackedByteArray = media.qoa_from(wav)
		var x: Dictionary = media.look_through(b)
		check(x.why == "" and x.kind == "qoa" and x.data == b and absf(x.seconds - 0.7) < 0.0001 and b.size() * 4.8 < wav.size(), "a .wav becomes a .qoa of a fifth: %d and %d" % [wav.size(), b.size()])
		var back: PackedByteArray = media.wav_from(b)
		var apart := 0.0
		for i in range(44, mini(back.size(), wav.size()), 2):
			apart += absf(back.decode_s16(i) - wav.decode_s16(i))
		check(back.size() == wav.size() and media.look_through(back).kind == "wav" and apart / samples.size() * 2 < 300, "and a .wav again: %.0f of 32768 apart" % (apart / samples.size() * 2))
		var same: PackedByteArray = media.wav_from(wav)
		check(same.size() == wav.size() and range(44, wav.size() - 40, 2).all(func(i: int) -> bool: return absi(same.decode_s16(i) - wav.decode_s16(i)) < 2), "a .wav comes back as it is")
		var made: AudioStream = media.sound_from(b)
		var plain: AudioStream = media.sound_from(wav)
		for from in [0.0, 0.31]:
			var one := made.instantiate_playback()
			var two := plain.instantiate_playback()
			one.start(from)
			two.start(from)
			var a: PackedVector2Array = one.mix_audio(1.0, 12000)
			var c: PackedVector2Array = two.mix_audio(1.0, 12000)
			var wrong := 0.0
			var whole := 0.0
			for i in a.size():
				wrong += a[i].distance_squared_to(c[i])
				whole += c[i].length_squared()
			check(whole > 0.0 and wrong < whole * 0.001, "it sounds the same from %.2f s on: %.6f of it is wrong" % [from, wrong / whole])
		var round_: AudioStream = load(HOME + "screens/sound.gd").looped(made)
		var player := round_.instantiate_playback()
		player.start(0.6)
		var after: PackedVector2Array = player.mix_audio(1.0, 44100)
		check(round_.loop_end == samples.size() / (4 if both else 2) and Array(after.slice(20000, 44000)).any(func(v: Vector2) -> bool: return absf(v.x) > 0.1), "and begins again as music: %d" % round_.loop_end)
		check(media.look_through(b.slice(0, b.size() - 1)).why != "", "half of one is refused")
		b.append(7)
		check(media.look_through(b).data == x.data, "what is behind it is left out")
	var liar: PackedByteArray = media.qoa_from(media.wav_file(tone(44100, 0.3), 44100, 1))
	for i in 4: liar[4 + i] = 255
	check(media.look_through(liar).why.contains("damaged"), "one that says it lasts a day is refused")


func _evened() -> void:
	var clips = load(HOME + "edit/clips.gd")
	var levels := PackedFloat32Array()
	for x in [[100, -75.0], [3, -20.0], [40, -75.0], [150, -30.0], [30, -72.0], [50, -28.0], [100, -76.0]]:
		for i in x[0]: levels.append(x[1])
	levels[20] = -10.0
	var part: Vector2 = clips.speech(levels, 4.73)
	check(absf(part.x - 0.94) < 0.011 and absf(part.y - 3.91) < 0.011, "silence in front and behind goes, a click and a pause don't count: %s" % part)
	var out: Dictionary = clips.evened({"levels": levels, "peak": -10.0}, 4.73)
	check(absf(clips.average(levels) + 27.5) < 0.6 and out.gain == 7.5, "a soft voice gets louder: %s" % out)
	check(clips.gain_for(levels, -4.0) == 3.0, "but never so much that it breaks up")
	for x in [[], range(300).map(func(_i): return -80.0), range(300).map(func(_i): return -20.0)]:
		check(clips.evened({"levels": PackedFloat32Array(x), "peak": -18.0}, x.size() / 100.0) == {}, "nothing to do for %d of the same" % x.size())
	# The click at 0.2 s is as loud as can be. It goes with the silence, so the voice gets as loud as without it.
	var peaks := PackedFloat32Array(Array(levels).map(func(x: float) -> float: return x + 10.0))
	peaks[20] = 0.0
	var clicked: Dictionary = clips.evened({"levels": levels, "peak": 0.0, "peaks": peaks}, 4.73)
	check(clicked.from == out.from and clicked.to == out.to and clicked.gain == 9.0, "a loud click that is cut off neither keeps a voice soft nor counts as one: %s" % clicked)
	peaks[200] = 0.0
	check(not clips.evened({"levels": levels, "peak": 0.0, "peaks": peaks}, 4.73).get("gain", 0.0) > 0.0, "one among the words does")
	var noisy := levels.duplicate()
	for i in noisy.size(): noisy[i] = maxf(noisy[i], -50.0)
	check(clips.speech(noisy, 4.73).distance_to(part) < 0.02, "a room with a hum is told from a voice")
	for i in noisy.size():
		if i > 160 and i < 300 and i % 20 < 8: noisy[i] = -80.0
	check(clips.speech(noisy, 4.73).distance_to(part) < 0.02, "also if there is nothing at all between the words")


## The same for the kinds that we unpack ourselves.
func _taken_at_random() -> void:
	OS.add_logger(catcher)
	var dice := RandomNumberGenerator.new()
	dice.seed = 28
	var turned := tone(44100, 0.05)
	turned.bswap16()
	var ima: PackedByteArray = media.wav_file(tone(44100, 0.05), 44100, 1)
	ima.encode_u16(20, 17)
	ima.encode_u16(32, 256)
	var good := [FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.flac"), aiff(turned), ima, FileAccess.get_file_as_bytes("res://dev/tests/sounds/two.m4a"),
		FileAccess.get_file_as_bytes("res://dev/tests/sounds/lossless.m4a")]
	var through := 0
	var before := Time.get_ticks_msec()
	var longest := 0
	for i in 1000:
		var b: PackedByteArray = good[i % 5].duplicate()
		for k in dice.randi_range(1, 8):
			b[dice.randi() % (b.size() if i % 10 < 5 else 100 if i % 5 < 3 else 900)] = dice.randi() % 256
		var now := Time.get_ticks_msec()
		var x := take(b)
		longest = maxi(longest, Time.get_ticks_msec() - now)
		if x.why == "":
			through += 1
			if media.look_through(x.data).why != "":
				check(false, "damage %d made something that can't be played" % i)
	OS.remove_logger(catcher)
	check(through > 100, "of 1000 damaged files %d get through, in %d ms, the longest in %d" % [through, Time.get_ticks_msec() - before, longest])


## A pack with sounds of all kinds and what pack.json says about them.
func _clips_of_a_pack() -> void:
	var to := OS.get_temp_dir().path_join("box_sounds_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(to + "/media")
	DirAccess.make_dir_recursive_absolute(to + "/scenarios")
	var put := func(path: String, b: PackedByteArray) -> void: FileAccess.open(to + "/" + path, FileAccess.WRITE).store_buffer(b)
	put.call("media/a.wav", media.wav_file(tone(44100, 2.0), 44100, 1))
	put.call("media/b.mp3", many(100))
	put.call("media/c.ogg", FileAccess.get_file_as_bytes("res://dev/tests/sounds/low.ogg") if FileAccess.file_exists("res://dev/tests/sounds/low.ogg") else PackedByteArray())
	put.call("media/d.wav", media.wav_file(tone(44100, 1.0), 44100, 1))
	put.call("media/e.wav", "no sound".to_ascii_buffer())
	put.call("pack.json", JSON.stringify({"format": 1, "scenarios": [], "clips": {"media/a.wav": {"gain": -3.5, "from": 0.5, "to": 1.75},
		"media/b.mp3": {"gain": 90, "from": 0.5}, "media/d.wav": {"from": 0.95}, "media/gone.wav": {"gain": 1}, "media/e.wav": 7}}).to_utf8_buffer())
	var reader = load(HOME + "format/reader.gd").new()
	reader.words_list = JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json"))
	reader.with_pieces = true
	reader.open(to)
	check(reader.whole_seconds("media/a.wav") == 2.0 and is_equal_approx(reader.sound_seconds("media/a.wav"), 1.25), "a trimmed .wav counts without what was cut off")
	check(absf(reader.whole_seconds("media/b.mp3") - 100 * 1152 / 44100.0) < 0.001, "an .mp3 has its length: %f" % reader.whole_seconds("media/b.mp3"))
	check(reader.clip("media/b.mp3") == {"gain": 12.0, "from": 0.5}, "no louder than 12 dB: %s" % reader.clip("media/b.mp3"))
	check(reader.clip("media/d.wav") == {} and reader.sound_seconds("media/d.wav") == 1.0, "one that would leave nothing is let be")
	check(reader.clip("media/gone.wav") == {} and reader.clip("media/e.wav") == {} and reader.whole_seconds("media/e.wav") == 0.0, "nothing for one that isn't there, or isn't a sound")
	var of_pack = media.new()
	var made: AudioStream = of_pack.sound(reader, "media/a.wav")
	check(made != null and made.get_meta("gain") == -3.5 and made.get_meta("from") == 0.5 and made.get_meta("to") == 1.75, "the sound knows it")
	var ahead = load(HOME + "format/media.gd").new()
	ahead.prepare(reader, ["media/a.wav", "media/b.mp3", "media/e.wav", "media/gone.wav", "media/a.wav", null])
	check(ahead._sounds.size() == 3 and ahead._made.is_empty() and ["media/a.wav", "media/b.mp3"].all(func(f: String) -> bool: return ahead.sound(reader, f).get_length() == of_pack.sound(reader, f).get_length() and ahead.sound(reader, f).get_meta_list() == of_pack.sound(reader, f).get_meta_list()) and ahead.sound(reader, "media/e.wav") == null, "several made ready at once are the same: %s" % [ahead._sounds.keys()])
	check(of_pack.sound(reader, "media/e.wav") == null and of_pack.sound(reader, "pack.json") == null and of_pack.sound(reader, 7) == null and of_pack.sound(reader, "media/gone.wav") == null, "and nothing else is one")
	of_pack._sounds.clear()
	check(of_pack.seconds(reader, "media/a.wav") == 1.25 and of_pack._sounds.is_empty(), "how long it is heard is known without reading it again")
	check(of_pack.seconds(reader, "media/e.wav") == 0.0 and of_pack.seconds(reader, 7) == 0.0 and of_pack.seconds(null, "media/a.wav") == 0.0, "and nothing else has a length")
	var player: Node = load(HOME + "screens/sound.gd").new()
	root.add_child(player)
	check(player.say_line(made, "near", 0.0, false) and absf(player._voice.volume_db + 3.5) < 0.01 and player._voice_end == 1.75, "it plays softer, and only so far")
	check(not player.say_line(made, "near", 1.3, false), "whoever comes in after its end hears nothing")
	var round_: AudioStream = player.looped(made)
	check(round_.loop_mode == AudioStreamWAV.LOOP_FORWARD and round_.loop_end == 88200 and made.loop_mode == AudioStreamWAV.LOOP_DISABLED, "music from a .wav begins again, a copy of it")
	check(player.looped(of_pack.sound(reader, "media/b.mp3")).loop, "and from an .mp3")
	player.play_music(made, "a", 50.0, false, 0.0)
	check(absf(player._music.volume_linear - 0.5 * db_to_linear(-3.5)) < 0.001, "music gets both, its loudness and what evens it out")
	player.let_go()
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(reader, func(path: String): return load(HOME + path))
	checker.check()
	var said: Array = reader.found.filter(func(f): return str(f.get("where", f.get("at", ""))).begins_with("clips"))
	check(said.size() == 4 and said.all(func(f): return f.level == "warning"), "and the check says what is wrong, as warnings: %s" % [said.map(func(f): return f.text)])
	for f in ["media/a.wav", "media/b.mp3", "media/c.ogg", "media/d.wav", "media/e.wav", "pack.json", "media", "scenarios", ""]:
		DirAccess.remove_absolute(to.path_join(f) if f != "" else to)
